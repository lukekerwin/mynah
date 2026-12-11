# Mynah · Folio

Mynah is a private notebook for spoken words. Give the writing the most space.
The window has a binding on the left, a readable page on the right and a small
engraving of sound in the margin. The two feather cuts in the mark form a pair
of quotation marks. They stand for speech and writing.

## Materials

Use the semantic roles in `app/Sources/Mynah/Theme.swift`. The app follows
Settings › Appearance, including Match system. The floating surfaces keep the same
dark plum background over any desktop.

| Role | Dark | Light |
| --- | --- | --- |
| Canvas | #231C25 | #FAF6EF |
| Sidebar | #301F2E | #EFE3DF |
| Card | #302731 | #FFFCF7 |
| Well | #261E28 | #F5EDE7 |
| Selection | #58354A | #E7CBD0 |
| Ink | #FFF3E7 | #372333 |
| Secondary | #D6C2C6 | #654F59 |
| Tertiary | #B49FA9 | #78606A |
| Accent | #FFB398 | #913B51 |
| Live text | #FFBE76 | #874413 |
| Ready | #9AD7B3 | #356B50 |
| Danger | #FF858B | #B02836 |

Peach and berry mark controls, selected navigation, figures and links. Use
`onInk` on filled actions. Pair status color with text. Warm amber marks command
mode and work in progress. Red marks capture, stop, errors and destructive actions.
The recording overlay and transcript panel use #352133 with cream and peach.

## Type and composition

Use New York (the system serif; chosen over Georgia for its lining figures) through `Theme.editorial` for titles (29 pt), the daily count (40),
section headings (19–21), date labels (17) and longer spoken text (15–17).
Use bundled Inter Variable through `Theme.font` for controls, navigation, Home
excerpts and explanations (13) and metadata (11.5). Keep native menus in the
system face. Pair every navigation symbol with its name and every status color
with text.

The binding is a 196 pt sidebar. Set the feather mark and Mynah wordmark below
the window buttons. Use 40 pt rows with labels beside the symbols and a filled
selection. Keep Settings and About below the sound engraving at the foot.
Center the page at up to 850 pt including 32 pt side margins. Allow vertical
scrolling down to the 820 × 560 minimum window size.

Use a continuous paper surface for reading and editing. The shared `Card`
component sets a ruled section heading and an optional caption. A 1 pt line
separates consecutive entries. Save tinted backgrounds for emphasis, such as
the shortcut guide, meeting lead and practice pane. Use 14 pt corners for
large surfaces, 8 for controls and 6 for tokens.

## Home

Pair today's date with engine status. Stack the permission prompt when needed,
the four figures, the shortcut guide and recent dictations in one column.
Use separate surfaces with 22 pt gaps so the live meter and key caps have
their own space. Lead the figures with today's word count in the accent color.
Align the two rows of shortcuts by key and action.

At 900 × 620, leave room for a complete first entry even with the permission
prompt. Set each of the five excerpts in Inter with two lines available and
16 pt between entries. Keep Copy visible on each row and See all history beside
the section heading so both actions are available before scrolling.

## Reading and editing

Every page follows Home: one column, each group of information on its own
surface, 22 pt between sections and 16 pt between standalone cards (transcripts,
snippets, tasks). Section headings are 19–21 pt New York; list items, transcript
bodies and task titles are Inter.

- History groups by local date under a serif date heading. Each dictation is a
  card with source, time and word count above the full text and a visible Copy.
- Meetings groups calls into one card per day with a 152 pt tinted date margin
  and 14 pt Inter titles; status badges sit at the row edge.
- Meeting detail leads with the summary (19 pt New York, inset 3 pt accent
  rule) in a tinted card, then key points, decisions, open questions, to-dos,
  speakers and transcript each in their own card. Transcript controls sit
  beside the section heading. The live state emphasises timer, mic status and
  Stop while keeping the transcript visible.
- To-dos uses one card per task, the same row inside a meeting: source link and
  owner beneath the title, deadline and edit at the edge. The count sits with
  the owner and completion filters.
- Dictionary has an entry card, then saved words grouped under a tinted initial.
  Snippets shows a spoken-to-written example, then one editing card per snippet.
- Settings keeps four underlined tabs (Dictation, Meetings, Models, System).
  Within a tab, related settings share a card; label and explanation on the
  left, control right-aligned (210 pt pickers, 240 pt for models). Appearance
  and Launch at login live in System.
- About centers the app icon between mirrored engravings, with licences in a
  separate card.

## Setup and floating surfaces

Setup pairs a 296 pt practice pane with permission, model and keyboard rows.
Use symbols for outstanding requests and checks for completed ones. Keep
practice available while setup runs. In the menu, put Paste last and All history
above the excerpts and group window, setup and quit actions along the bottom.

The 48 pt recording display pairs the mode name with its meter. The live panel
uses a tinted heading, a 54 pt speaker and timestamp margin, and a persistent
action strip. The newest line has the most contrast. Keep the collapsed timer
compact enough to sit at the edge of the screen.

## Identity and motion

`MynahMark` and both SVGs use two adjacent 10 × 16 feather paths. Use a single
color for the menu template. Regenerate the icon set, README image and installer
background with `bash scripts/render_assets.sh`. The original marks and linework
are drawn in source. No extra fonts are required.

`SoundLines` is static marginal decoration, hidden from assistive technology.
Reserve animation for the live meter, capture and processing indicators, switches
and pressed states. The meter tracks levels over 55 ms. Buttons and switches ease
out over 100 and 150 ms respectively. Keep page changes immediate.
