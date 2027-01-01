# Cycle Rush Online

Arcade bike racing for five, in the browser. Made in [Rive](https://rive.app) (AnimaScript and WGSL), with rooms on Firebase.

Write your name, pick a rider and a bike, then:

- **Create a room**: everybody sees it in the list. Choose the map, the hour and the weather, and start whenever you like,
  from two riders up to five. Bots can take the free seats if you switch them on.
- **Join** a room from the list. Whoever has been in it longest starts the race.
- **Play against bots**: right away, without waiting for anyone.

## Play it from GitHub Pages

Settings → Pages → Source: *Deploy from a branch*, branch `main`, folder `/ (root)` → Save. After a minute or two the game is at
https://smakh2004.github.io/cycle-rush/

## Controls

`W` pedal, `A` `D` steer, `S` brake, `Space` hold and let go to hop, `Shift` sprint, `C` camera. In the air: `A` `D` spin,
`W` frontflip, `S` backflip, `J` tabletop, `K` superman, `L` tailwhip, `U` barspin, `I` no hander, `O` can-can.
On a phone: hold to pedal, slide to steer, flick up to hop, tap twice to sprint, swipe in the air for tricks.

## What is where

| | |
|---|---|
| `index.html`, `style.css`, `main.js` | the page: loading, the waiting room, talking to the game |
| `net.js` | rooms, seats and live positions in the Firebase Realtime Database |
| `version.txt` | raised with every update (and `VERSION` in `main.js`), so that an old page renews itself |
| `config.js` | which Firebase project; these values are public by design, the rules decide what is allowed |
| `cycle-rush-online.riv.gz` | the built game |
| `game/` | its source; `net.as` is the network part |
| `database.rules.json` | the rules of the database, written by `tools/make_rules.py` |

How it works: every player rides their own bike and sends its state ten times a second; the others carry it on from there
in between. The player in the lowest seat also rides the bots, and the next one takes over if they leave.

Run it here: `node tools/serve.mjs`, then http://localhost:5055. After a change in `game/`: `sh tools/build.sh`.
After a change in the rules: `python tools/make_rules.py`, then `firebase deploy --only database`.

The free plan of Firebase takes 100 players at the same moment.

## Credits

Voices by [ElevenLabs](https://elevenlabs.io). Barlow Condensed under the SIL Open Font License (`fonts/BarlowCondensed-OFL.txt`).
