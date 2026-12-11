"""Deterministic personal-dictionary correction.

Small cleanup models ignore vocabulary lists, and Parakeet can't be biased at
all, so after cleanup we fix near-miss spellings ourselves: a 1-3 word window
is replaced by a dictionary term when it *sounds* the same (metaphone key within
one edit, same first sound) and is spelled similarly. Conservative on purpose:
a missed fix is cheaper than a wrong word, so ordinary English words are left
alone unless they're the exact term.
"""

import re
from difflib import SequenceMatcher
from dataclasses import dataclass
from functools import cache, lru_cache
from pathlib import Path

import jellyfish

_WORD = re.compile(r"[A-Za-z0-9][A-Za-z0-9'\-]*")
_JOINABLE = re.compile(r"[A-Za-z0-9'\- ]+")
_DIGIT_WORDS = {"zero": "0", "oh": "0", "one": "1", "two": "2", "three": "3", "four": "4", "five": "5",
                "six": "6", "seven": "7", "eight": "8", "nine": "9"}


@cache
def _common_words() -> frozenset[str]:
    # Lowercase entries in the system word list are ordinary words; capitalized
    # ones are proper nouns, which we *do* want to be correctable.
    path = Path("/usr/share/dict/words")
    if not path.exists():
        return frozenset()
    return frozenset(w for w in path.read_text().split() if w.islower())


def preload() -> None:
    """Read the word list now (~30 ms) rather than during the first dictation."""
    _common_words()


def _letters(s: str) -> str:
    return re.sub(r"[^a-z]", "", s.lower())


def _alnum(s: str) -> str:
    """Letters + digits, with spoken digits folded in: "S three" -> "s3"."""
    words = [_DIGIT_WORDS.get(w, w) for w in re.findall(r"[a-z0-9]+", s.lower())]
    return "".join(words)


def _key(letters: str) -> str:
    # metaphone writes "th" as "0"; treat it like "t" (Thomas ~ Tomasz)
    return jellyfish.metaphone(letters).replace("0", "T") if letters else ""


@dataclass(frozen=True)
class _Term:
    text: str
    letters: str
    key: str  # metaphone of `letters`


@dataclass(frozen=True)
class _Index:
    """A vocabulary prepared for lookup, so each span is compared only with the terms
    it could match instead of with every term."""
    by_alnum: dict[str, tuple[str, ...]]  # terms with digits ("S3"), by letters+digits
    by_letters: dict[str, tuple[_Term, ...]]  # the rest, by letters alone
    by_sound: dict[str, tuple[_Term, ...]]  # the rest, by first metaphone character


@lru_cache(maxsize=8)
def _index(vocab: tuple[str, ...]) -> _Index:
    by_alnum: dict[str, list[str]] = {}
    by_letters: dict[str, list[_Term]] = {}
    by_sound: dict[str, list[_Term]] = {}
    for text in dict.fromkeys(v.strip() for v in vocab):
        if not _alnum(text):
            continue
        if any(ch.isdigit() for ch in text):
            # "S3", "M2", "GPT4": phonetics don't help with digits; these only match
            # the same letters+digits (spoken digits allowed).
            by_alnum.setdefault(_alnum(text), []).append(text)
            continue
        term = _Term(text, _letters(text), _key(_letters(text)))
        by_letters.setdefault(term.letters, []).append(term)
        if term.key:
            by_sound.setdefault(term.key[0], []).append(term)
    freeze = lambda d: {k: tuple(v) for k, v in d.items()}  # noqa: E731
    return _Index(freeze(by_alnum), freeze(by_letters), freeze(by_sound))


def _matches(span: str, index: _Index):
    """Yield (similarity, term) for each dictionary term `span` should become."""
    for text in index.by_alnum.get(_alnum(span), ()) if index.by_alnum else ():
        if span != text:
            yield 1.0, text

    letters = _letters(span)
    words = span.lower().split()
    common = _common_words()
    exact = index.by_letters.get(letters, ())
    for term in exact:
        # Pure re-casing/re-spacing ("postgres" -> "Postgres", "use effect" -> "useEffect"),
        # except plain English words ("go" shouldn't become "Go" everywhere).
        if not (len(words) == 1 and words[0] in common and span.lower() == term.text.lower()):
            yield 1.0, term.text

    # Sounds alike. Everything that depends only on the span is checked first: most
    # spans are ordinary words and stop here.
    if len(letters) < 3 or any(ch.isdigit() for ch in span):
        return
    if len(words) == 1 and words[0].strip("'-") in common:
        return
    key = _key(letters)
    if not key:
        return
    all_common = all(w in common for w in words)
    for term in index.by_sound.get(key[0], ()):
        if term.letters == letters:
            continue  # handled above
        allowed = 1 if len(term.key) >= 3 else 0
        if jellyfish.levenshtein_distance(key, term.key) > allowed:
            continue
        sim = SequenceMatcher(None, letters, term.letters).ratio()
        # e.g. "super base" -> Supabase is fine, "use the effect" -> useEffect is not
        if all_common and (abs(len(letters) - len(term.letters)) > 1 or sim < 0.8):
            continue
        if sim >= 0.6:
            yield sim, term.text


def apply_vocab(text: str, vocab: list[str]) -> str:
    if not text or not vocab:
        return text
    index = _index(tuple(vocab))
    if not (index.by_alnum or index.by_letters):
        return text
    tokens = list(_WORD.finditer(text))

    candidates = []  # (similarity, -n_words, first_token, n_words, term)
    for i in range(len(tokens)):
        for n in (1, 2, 3):
            if i + n > len(tokens):
                break
            span = text[tokens[i].start():tokens[i + n - 1].end()]
            if not _JOINABLE.fullmatch(span):
                break
            for sim, term in _matches(span, index):
                candidates.append((sim, -n, i, n, term))

    # Best matches first; skip any that overlap an already-chosen span.
    taken: set[int] = set()
    chosen = []
    for sim, _, i, n, term in sorted(candidates, reverse=True):
        idx = set(range(i, i + n))
        if idx & taken:
            continue
        taken |= idx
        chosen.append((i, n, term))

    out, cursor = [], 0
    for i, n, term in sorted(chosen):
        start, end = tokens[i].start(), tokens[i + n - 1].end()
        out += [text[cursor:start], term]
        cursor = end
    out.append(text[cursor:])
    return "".join(out)
