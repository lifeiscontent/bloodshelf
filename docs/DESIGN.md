# Design

Bloodshelf looks like a shelf of media at home. All apps use the same rules. The values are in `client/tokens.blood` for the Mac, the iPhone and the iPad, and in `web/style.blood` for the web.

## Ideas

- **The shelf.** Closed cases stand beside each other. The case of the title that you choose opens, and its picture fills the page. This is the one bold thing in the design. All other parts are quiet.
- **The picture gives the colour.** The frame is dark and has no colour. The colour behind a page comes from the picture of the title.
- **Few places.** Tonight helps you choose one thing. Library shows all films and shows, Music shows all albums, Photos shows all photos, the newest first, and TV shows what is on now. A place without content is not in the bar. Your account, the people and the server are on one page, behind your tile.
- **Photos keep their shape.** A row of photos fills the width, and no photo loses its edges. One photo has the whole window, and the words above it go away with one push. A home video is between the photos of its day, with its length in the corner.
- **TV starts with now.** The first page of TV has one card for each channel, with its program and how much of it is over. The guide and the recordings are one push away. In the guide, the red line is now, and the programs of now are lighter. A red mark always means a recording.
- **Music stays with you.** While a song plays, a bar with it is at the bottom of each page. It is the only part that is above a page. A push on it shows the cover in full size.
- **One main action.** Each page has one white button. Other buttons are thin white over the picture.

## Colours

| Name | Value | Use |
| --- | --- | --- |
| Ground | `#111012` | Behind all pages |
| Lift | `#1b1a1d`, `#262428`, `#3a373c` | Panels, menus, and the choice in a control |
| Ink | `#f5f3f4` | Names and the main button |
| Text | `#ddd9db` | Plots |
| Quiet | `#b8b2b6` | Facts |
| Pink | `#ff5c7f` | Progress, the choice of now, and the mark |

Pink is never the colour of a button or of a large area. A person, and a title without a picture, get a colour from their name. It is the same in each app.

The apps blend colours in linear light, and a browser does not. Thus the thin white over a picture has a smaller opacity in `client/tokens.blood`.

## Type

The typeface is Instrument Sans. Titles use its narrow width in bold, so that they can be large. All other text uses the normal width. Text has sentence case. Facts have space between them, and no dots or lines.

| Name | Points | Use |
| --- | --- | --- |
| Page | 28 | The name of a page |
| Sheet | 22 | The title of a question, and of the song that plays |
| Part | 18 | A part of a page |
| Group | 16 | The name above a group, and a field on a phone |
| Body | 15 | Plots, buttons and names in a list |
| Label | 14 | Names below posters, facts and menus |
| Note | 13 | What is below a name, and small buttons |
| Fine | 12 | Notes of other companies, and keys |

## Corners

A panel has corners of 16 points, a card 12, a control 10, a poster or a small button 8, and a part inside a control 6. A part inside another part has the next smaller corner.

## Motion

Motion answers a person. A case opens, the shelf rolls to it, and the picture changes with a fade. Nothing moves without a cause. When the system asks for less motion, the pages change without it. `client/motion_tests.blood` steps the shelf 120 times for each second and refuses a jump or a turn back.

## Words

- Use short words that a person knows from home: shelf, film, show, watch.
- A button says what it does: "Add a person", "Let them watch".
- An error tells what is wrong and what to do. It does not say sorry.
