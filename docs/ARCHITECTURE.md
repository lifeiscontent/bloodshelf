# Architecture

This page shows where each part of Bloodshelf is, and how the parts work together. For the look of the apps, read [DESIGN.md](DESIGN.md).

## The parts

```
  Mac app          iPhone and iPad app          browser
  mac/             ios/                         web/ (WebAssembly)
     \               /                            |
      client/  (pages and questions)              |
      away/    (from a different home)            |
      cast/    (Chromecast)                       |
            \                                     |
             +------------ HTTP ------------------+
                            |
                     the server (/)
            catalogue, media, accounts, live TV
                            |
       decoders: dts/ truehd/ wma/ wmv/ vp6/ theora/ wavpack/ ape/ ...
```

All parts are packages of one Blood workspace.

| Package | Directory | What it does |
| --- | --- | --- |
| `bloodshelf` | `/` | The server, which is one program |
| `bloodshelf_client` | `client/` | All pages of the Mac, iPhone and iPad apps, and their questions for the server |
| `bloodshelf_mac` | `mac/` | The window, the player and the updates of the Mac app |
| `bloodshelf_ios` | `ios/` | The same for the iPhone and the iPad. UIKit and AVKit are in `phone.m` |
| `bloodshelf_web` | `web/` | The web app. `web/wasm/` is its entry in the browser |
| `bloodshelf_cast` | `cast/` | The line to a Chromecast |
| `bloodshelf_away` | `away/` | The connection between two homes |
| `demo` | `demo/` | The invented library of `--demo` |
| `dts`, `truehd`, `wma`, `wmv`, `vp6`, `dv`, `wavpack`, `ape`, `tta`, `dsd`, `mpc`, `shn`, `voice`, `subpics` | the same names | One decoder each. They know nothing about the server |

Other decoders and the encoders come from [bloodmpeg](https://github.com/HarjjotSinghh/bloodmpeg). The MKV and MP4 containers come from [remux.blood](https://github.com/8bury/remux.blood).

## The server

`main.blood` reads the options, opens the catalogue and starts the tasks. `server.blood` has the table of HTTP addresses. Each other file adds its own addresses, for example `add_tv_routes` in `tv.blood`. Each address has a number, and no two addresses can have the same one.

**Access.** `door.blood` and `accounts.blood` find out who asks. A question about media always goes through `item_path(id, person)` or a function like it. It gives no file when the person cannot see it, and the answer is then the same as for a file that does not exist.

**The catalogue** is one SQLite file. The steps that make its tables are in `library.blood`. Never change a step that a release had: add a new one.

**The tasks** run beside the HTTP server, and stop with it:

| Task | What it does |
| --- | --- |
| `keep_library` | Looks for new and removed files, and gets artwork |
| `keep_intros` | Finds the openings and the credits of the shows |
| `make_copies` | Makes the files that people download |
| `keep_guides`, `record_tv`, `receive_all` | Live TV: the guide, the recordings and the tuners |
| `keep_afar` | Waits for apps in different homes |

## The path of a video

1. **The file becomes an index.** MP4 and MKV files have one. For all other kinds, a reader such as `avi.blood`, `asf.blood` or `transport.blood` makes it. The result is a *reel* (`reel.blood`): the header of an MP4 file that does not exist, and the places of its bytes in the real file. Nothing is copied. Thus the rest of the server knows only MP4 and MKV.
2. **The server offers what it has.** `segments.blood` cuts the video into pieces at its key pictures. `hls.blood` lists the pieces and the qualities. The original comes first, when the device can play it.
3. **The server changes only what it must.** `sound.blood` changes sound to AAC. `convert.blood` makes smaller pictures, or H.264 pictures from old kinds. `tones.blood` and `dolby.blood` change HDR colours for a normal screen. It makes a piece when a player asks for it, and does not keep the result on the disk.
4. **The processor sets the limit.** `pace.blood` measures how fast the computer changes pictures. The list has only the qualities that the computer can make in time.

To add a kind of file, write a reader that makes a reel. To add a kind of sound, write a decoder in its own package, and open it in `hearing.blood`.

Live TV uses the same idea. `live.blood` keeps one connection to the tuner for each channel, and `antenna.blood` cuts the stream into pieces. All people who watch the channel get the same pieces.

## The apps

The pages are in `client/`, and both apps use them. A page is a function that draws a `State`.

- `app.blood` has the `State` and each message. `on` changes the state for a message. It does not talk to the server or to the system. It gives an `Order` when something outside the page must happen.
- `session.blood` carries out most orders, and puts the questions for the server in a line.
- `server.blood` asks the questions in other threads, and gives the answers back. Thus the window never waits for the network.
- `mac/main.blood` and `ios/main.blood` connect these parts to the system. They contain only what is different between the two.

The player of each app is the one of Apple. On the Mac, the app gets each picture from AVPlayer and draws its own controls above it. On the iPhone and the iPad, the film is in the player of the system, which has the small picture and AirPlay.

The apps use only the sizes and the colours of `client/tokens.blood`. `scripts/check.sh` refuses others.

## The web app

The server makes the first HTML of each page with the package `bloodshelf_web`, and the browser then runs the same package as WebAssembly. Thus a page shows before the program is there. The web app can do less than the apps, because some parts wait for [blood-web](https://github.com/anomalyco/blood-web). The open issues with "Web:" in the name tell which.

## From a different home

Each server has a key, and the app knows the public part of it. The two sides find each other at a meeting place, then make an encrypted connection with [blood-p2p](https://github.com/anomalyco/blood-p2p). `away/` carries ordinary HTTP connections through it: the app talks to a port on its own device, and the server gets the connection as if it came from a near device. Thus no other part knows about it. The accounts and their limits are the same.

## Services

In Blood, a function names each part of the outside world that it needs, such as `std.sys.Fs` for files or `sql.Db` for the catalogue. The server has its own services of this kind, such as `Segments`, `Reels` and `Live`. `main.blood` provides the real ones. A test provides a small one in its place, for example a directory in memory.

## Check a change

```
sh scripts/check.sh      the lint and all tests without a browser
sh e2e/run.sh            the server with real files and a real browser
./bloodshelf --demo      all pages, with an invented library
```

GitHub runs the same checks on Linux and macOS, builds the apps, and installs the Mac app with its Homebrew cask. A release starts only by hand, and a person must approve it.
