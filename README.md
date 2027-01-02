# Bloodshelf

Bloodshelf is a media server and its apps, written in [Blood](https://github.com/anomalyco/blood). It plays the media in a directory on your computer: films, shows, music, photos and home videos. With a tuner or a list of channels, it also plays and records live TV. Your accounts stay on your own server: no company takes part in a sign-in.

![The first page of Bloodshelf: a large picture of one title, with a shelf of titles below it](docs/images/tonight.webp)

It is early. Read [what it cannot do yet](#what-it-cannot-do-yet) before you use it.

## Look at it without your own media

[Build the server](#start-the-server-without-the-app), then start the demo and open `http://localhost:8666`:

```
./bloodshelf --demo
```

The demo has its own library of films, shows, music and photos. All of it is invented, and the server paints and composes it on your computer. The first start takes about 20 seconds. At first, each film shows one still picture. The moving pictures follow in the background, and all of them are there after 10 to 15 minutes. The files go into the cache directory of your account, and the demo starts again as new each time. It does not touch your own library.

| The library | A show |
| --- | --- |
| ![The library, with playlists and posters](docs/images/library.webp) | ![The page of a show, with its episodes](docs/images/show.webp) |

## Use the app for the Mac

The app has the server inside it. Open the app and choose the directory with your media. To use other devices, open your page with the tile at the top right, and choose "Let them watch". The app then shows the address for them. The server stops when you close the app.

The app updates itself. It looks for a new version while it runs, and installs only an app with the signature of Seriously Serious LLC. The new version starts the next time you open the app. An app that you build yourself does not do this.

There is no download yet. To build the app, see [The apps](#the-apps).

## Watch from a different home

Your server can stay at home, and your devices can use it from each place with internet. You do not change your router. Open your page in an app, and turn on "Watch from a different home". Your apps then find the server themselves: at home directly, and everywhere else over the internet.

To invite a person, choose "Invite to your home" or "Invite a guest", then "Copy invitation", and send them the text. On a device with Bloodshelf, they paste it in place of the address.

The two sides meet at `wss://p2p.anoma.ly/ws`, which is a public service of the makers of [blood-p2p](https://github.com/anomalyco/blood-p2p). Then they connect directly when the two networks permit it. When they do not, the meeting place carries the data, and this is slower. It sees the internet addresses of both sides. It cannot read the data, because only your devices and your server have the keys. You can run your own meeting place: give its address to `PUT /api/away` as `{"on": true, "place": "wss://..."}`.

The web app cannot do this. A TV with Chromecast or AirPlay cannot play from a server in a different home. The iPhone gets a download from a different home only while the app is open.

## Put the server on a rented computer

You need a computer with Linux and systemd, and a name that has the address of that computer. This command installs the server, gets a certificate from Let's Encrypt, and starts the server with the computer. It needs the first release, which does not exist yet.

```
curl -fsSL https://raw.githubusercontent.com/seriouslyseriousllc/bloodshelf/main/scripts/install.sh |
    sudo sh -s -- --name media.example.com
```

Open the link that it shows, and make your account. Then type `https://media.example.com` in the apps. The Mac app can copy your media to the server.

The server gets new versions each night. When a new version does not start, the old one runs again. Your media is in `/srv/media`; `--media DIRECTORY` uses a different directory. At home, leave out `--name`: the server then uses port 8666, without HTTPS. To use TMDB, put `TMDB_TOKEN=...` in `/etc/bloodshelf/environment` and run `sudo systemctl restart bloodshelf`. `sudo sh /opt/bloodshelf/now/install.sh --remove` removes the server and keeps your media.

## Start the server without the app

You need Blood 0.0.30 on macOS or Linux. `scripts/install-toolchain.sh` puts that version in `.toolchain/`. To build the web app, you also need LLVM with `wasm-ld`: on a Mac, run `brew install llvm lld`.

```
sh scripts/build.sh
./bloodshelf ~/Media
```

Then open `http://localhost:8666`, or use the app for the Mac, the iPhone or the iPad.

To use other devices, add `--lan`. The server then shows a setup code. Use the code to make your account, which owns the server. Without a certificate, the connection has no encryption. Then use it only on a network that you trust.

```
./bloodshelf --lan ~/Movies
```

To use the server from the internet, you need a name for it and a certificate for that name, for example from Let's Encrypt. Bloodshelf then uses HTTPS. It reads the two files again when they change, thus a renewed certificate does not need a restart.

```
./bloodshelf --lan --port 443 --address https://media.example.com \
    --certificate fullchain.pem --key privkey.pem ~/Movies
```

When a different program on the same computer does the HTTPS, such as Caddy, use `--address` without the other three options.

If you forget your password, start the server with `--recover YOUR_NAME`. It shows a link that gives you a new one. This also turns off the second step of the sign-in.

## Names of files

Bloodshelf reads names such as `Alien.1979.mp4`, `The.Wire.S01E02.mkv` and `The Wire/Season 1/02 - The Detail.mkv`. A mark such as `{tmdb-348}` or `{imdb-tt0078748}` in the name of a file or a directory tells which work it is. It uses artwork, `.nfo` files and subtitles (`.srt`, `.vtt`, `.ass`, `.ssa`, `.smi`, `.sup`, `.idx`) that are beside a video. The `.nfo` files of Kodi, also `movie.nfo` and `tvshow.nfo`, come before TMDB: the title, the year, the plot, the genres, the age, the rating, the collection, the director and the actors. TMDB gives the parts that they do not have. Without TMDB, an episode gets its name from the name of the file, such as `The Wire - S01E02 - The Detail.mkv`. For music, it reads the tags in the files. A song without tags gets the name of its file, and the name of its directory is the album. The cover comes from the song, or from a picture such as `cover.jpg` beside it.

For photos, each directory is an album. The date comes from the camera, or from the name or the time of the file. Pictures beside a film are its artwork, unless a camera made them. A video from a phone or a camera is a home video, and so is a video in a directory such as `Home videos`. It appears between the photos of its day. If the server is wrong, the owner can move the video with "Home video" or "Not a home video" on its page.

To get more artwork and descriptions from TMDB, open You in the app, then “Other services”, and give an API read access token. The variable `TMDB_TOKEN` does the same. TMDB also gives the age that a film is for. This product uses the TMDB API but is not endorsed or certified by TMDB.

## TVs without an app

A TV, a console or a player that uses DLNA can play from your library. Open You, then “Other services”, turn on “TVs with DLNA”, and choose a person. The device then finds the server by itself. It shows the films, shows, music and photos that this person can see, with their limits.

- DLNA has no sign-in. Each device in your home network can see the library of that person. Choose a person with limits if children use the TV.
- The server must let other devices watch.
- The player gets each video as it is. If it does not know the format, it cannot play the video. Songs in rare formats come as WAV.
- DLNA does not tell the server the place in a film. To continue on a different device, use an app.

## Tell other programs what plays

A program can learn when something plays, for example to make the room dark for a film. Open You, then “Other services”, and give the address to “Other programs”. Home Assistant gives such an address for an automation with a webhook. The server sends a `POST` with JSON:

```json
{"event":"play","at":1767225600,"person":"Ada","device":"iPhone","stars":0,
 "media":{"kind":"video","id":5,"title":"Harbour","artist":"","season":0,"episode":0,"position_ms":0,"duration_ms":0}}
```

`event` is `play`, `pause`, `resume`, `stop`, `watched`, `rated` or `added`. When you save the address, the server sends `test`, which has no `media`. `kind` is `video`, `song` or `channel`. `duration_ms` is 0 when the server does not know the place in the film. A browser does not tell when a person pauses.

## Live TV

Open your account page and push "Add channels". Bloodshelf finds an [HDHomeRun](https://www.silicondust.com) tuner in your home network without an address. For other channels, give the address of an M3U list. The guide comes from the tuner, from the list, or from an XMLTV address, which can end with `.gz`. Only the owner can add channels, and guests do not see them.

Recordings go in the directory `Recordings` of your media directory, and they are in the library after their end. The server starts one minute early and stops two minutes late. It stops with a message when the disk is full. The channels that people watch use up to some gigabytes beside the database, and the server removes them after that.

Live TV is new. It works with a pretend HDHomeRun tuner and with lists in the tests, but not yet with a real tuner. If yours does not work, [open an issue](https://github.com/seriouslyseriousllc/bloodshelf/issues).

## What it does

- It plays MP4, MOV, MKV, WebM, AVI, FLV, WMV, ASF, WTV, DVR-MS, OGV, OGM, MPEG-TS, M2TS, MPEG, VOB and DV files. The pictures can be H.264, HEVC, AV1, VP9, VP8, MPEG-4 (DivX and Xvid), the three first versions of the MPEG-4 of Microsoft (DivX 3), Windows Media 7, 8 and 9, VC-1, H.263, Sorenson Spark and VP6 (the formats of old Flash films), MPEG-2, MPEG-1, Theora, VP3, Motion JPEG or DV (the tapes of camcorders, with DVCAM, DVCPRO, DVCPRO50 and DVCPRO HD). It changes the pictures or the sound when a device cannot play them, and it repairs the lines of old interlaced recordings.
- The quality follows the speed of the network. The player gets the original when the network is fast enough, and a smaller picture when it is not. In Firefox, the quality is fixed.
- A screen with HDR gets the original light of an HDR film (HDR10 or HLG). For all other screens, the server changes the light and the colours, thus the film does not look grey. Firefox shows the original file, with pale colours.
- It plays films with Dolby Vision. A film with only Dolby Vision (profile 5) goes unchanged to an iPhone, an iPad or a browser that says that it can show it. For all other screens, the server calculates the correct colours from the data of Dolby in the file. From the other profiles, it uses the HDR10 or HLG picture, without the additional layer of a disc.
- The server measures how fast its processor is, and offers only the qualities that it can make while a video plays. A server with one slow core sends the files as they are.
- A device gets Dolby Digital and FLAC sound as the file has it, when it can play that. Other devices get AAC.
- It changes the sound of old cameras, games and QuickTime movies to AAC: sound without compression in all its forms, ADPCM (Microsoft, IMA and QuickTime), A-law and µ-law.
- It changes the sound of telephones to AAC: AMR and AMR-WB, which most old phone videos (`.3gp`) have, GSM 06.10, and QCELP, which QuickTime calls PureVoice.
- It changes sound with more than 96000 samples in a second to AAC with 48000 or 44100.
- It makes 5.1 sound from a track with more than two channels, also from one with 7.1. A slow network and a Chromecast get stereo sound.
- It changes WMA (versions 1 and 2), DTS and Dolby TrueHD to AAC, with or without Atmos. From DTS-HD it uses the core, which has all the channels in normal DTS quality. A file with DTS-HD sound that has no core plays without sound. In an M2TS file, it uses the Dolby Digital sound that each disc has beside TrueHD.
- It continues where you stopped, and plays the next episode.
- The page of a film or a show has its trailers, deleted scenes, interviews and other extras. Give them the names that Plex and Jellyfin use: `Film (2020)-trailer.mp4` next to the film, or a directory such as `Trailers` or `Deleted Scenes` with the film.
- A film or an episode with more than one file is one title. Its page has a button for each version, such as `4K HDR`, `1080p` or `Director's cut, 1080p`. The name of the version comes from the file: `Film (2001) {edition-Name}.mkv`, `Film (2001) - Name.mkv`, or a known word such as `Extended`. Files of the same length share one position.
- You can save a film or a show for later. It has its own row on the first page, and it goes away when you finished it.
- You can give a film, a show or a song one to five stars. Each person has their own stars. The library can show what you like best first, and the music can play only your favourites.
- A sleep timer stops what plays after 15 to 90 minutes, or at the end of the film, the episode or the song. On the iPhone, it also works for music while the phone is locked. Set it before a film starts there.
- The apps can download a film, an episode or a season, and play it without the server. Choose the original or a smaller size, and the language of the sound. The iPhone gets the file while the app sleeps. Your position goes to the server when it answers again. Subtitles that are text come with the file. Subtitles that are pictures need the server. The owner can switch downloads off for a person.
- The apps can download albums and playlists too, and play them without the server. When a playlist changes on the server, the device gets the same songs. Each song stays the file that it is on the server. A song in a format that Apple devices cannot play, such as WMA or Ogg, comes as WAV, which is larger. On the iPhone, the songs come while the app is open.
- In the apps, one button skips the intro or the credits, and one starts the next episode. The server uses the chapters of the file. Without chapters, it finds the music that the episodes of a season share. A season needs two episodes for this.
- The apps can play a video on a TV with a Chromecast. The device is then the remote control: pause, place, volume, sound, subtitles and the next episode. The TV gets the video from the server itself, thus you can close the app. Its address opens only that video, for 12 hours, and it stops when you sign out. The server needs an account and an address that the TV can reach. Subtitles that are pictures do not go to the TV.
- The apps can also play music on a TV. The TV gets the next songs in advance, thus the music goes on while the phone sleeps. The TV gets MP3, AAC, FLAC and WAV as the file has them, and the other kinds as AAC. When you stop the TV, you can go on with the song on your device.
- The players on the Mac, the iPhone and the iPad have the button for AirPlay.
- The media keys and the panel "Now Playing" of the Mac control films, channels and music.
- In the apps, the page of a film has a picture of each chapter. A click starts the film there.
- The players of the Mac app and the web app find more subtitles during a film, and show them at once.
- The Mac app shows the chapters on the line of the time. The keys up and down go to the next and the previous chapter, and `S` skips.
- A film or a show can play slower or faster, from half the speed to two times the speed. Voices keep their height. The next episode keeps the speed. On the Mac, the keys `[` and `]` change it too.
- In the apps for the Mac, the iPhone and the iPad, people in different places can watch together. Play, pause and skip work for all of them, and the next episode starts for all of them. The apps wait for a person whose network is slow. The web app and guests cannot do this.
- It plays music: MP3, AAC, ALAC, FLAC, WAV and AIFF with the original sound, and WAV and AIFF files with an old codec, Ogg files with Opus, Vorbis or FLAC, WMA files (versions 1 and 2), WavPack, Monkey's Audio (version 3.80 and later), True Audio, Musepack (versions 7 and 8), Shorten, AMR, MKA, the DSF and DFF files of an SACD, and files with only Dolby Digital, DTS or MP2 packets as AAC. Audiobooks (M4B) are also music files. On the Mac, the iPhone and the iPad, there is no pause between two songs, thus a live album plays as one piece. At home, the apps get a converted song as it is in the file, without AAC, thus a lossless song stays lossless. The music goes on while you use the other pages. On the iPhone and the iPad, it also goes on while you use a different app.
- The web app plays all these songs in each browser. A browser that cannot play the format gets AAC or a WAV file, which the server calculates while the song plays.
- It shows the words of a song, from an `.lrc` or `.txt` file with the same name or from the tags. In the apps, words with times follow the music, and a click on a line goes to its place.
- In the apps, all songs play equally loud. The server measures each song, as ITU-R BS.1770 tells, thus your files need no tags for this. An album keeps its quiet songs. You can turn this off.
- Each person makes their own playlists, with songs or with films and episodes. Songs can repeat, mix, and play next or last. The music page shows one genre when you choose it.
- It shows photos by month or by album, in full size, and as a slideshow: JPEG, HEIC, PNG, WebP, GIF, TIFF, BMP, and the RAW files of most cameras. For a RAW file, it shows the picture that the camera put in the file. The original stays as it is.
- It plays live TV with a guide of up to two weeks. You can pause a channel and go back up to 90 minutes. Two people who watch one channel use one tuner.
- A station can send AAC sound in LATM packets, and can change between stereo and 5.1 sound.
- It records a program, or each new episode of a series. It does not record an episode again that it has.
- It finds subtitles at OpenSubtitles.com in 43 languages. Those that a person made for the same file come first. The server puts them next to the video. The owner gives a free key from OpenSubtitles in “Other services”. OpenSubtitles receives the title, the year and a number that the server makes from the file.
- It shows subtitles, and lets you choose the language of the sound. The apps also show subtitles that are pictures: those of Blu-ray discs, DVDs and TV, in the video file or next to it (`.sup`, `.idx` with `.sub`).
- It finds new and removed files while it runs.
- The server inside the Mac app can go on when you close the app, and start when you log in. Choose "Keep the server on" on your page.
- The Mac app copies media to a server on a different computer, with the directories around it. A copy continues after the connection was gone.
- A film in more than one file, such as `Harbour cd1.avi` and `Harbour cd2.avi`, is one title. In the apps, the next part starts by itself. A download has only the part that you choose.
- The owner can remove a film, a season or a show. The files stay on the server for 30 days, and the owner can put them back.
- Each person has an account, and their own watch history. The owner invites people to the home, or as guests. A child needs no password.
- The owner sees what plays now: who plays it, on which device, and if the server converts it. Without the statistics, the server does not keep a list of this. For a browser, it does not know the place in the film.
- The owner can stop what plays on a device. The player closes and tells the person why. Music on an iPhone that is locked stops when the phone asks for the next song.
- The owner can keep statistics: what each person played, for how long and on which device, in the last 7 days, 30 days or year. They are off at first. When they are on, each person sees that on their page. When the owner turns them off, the server deletes them.
- The owner chooses the libraries and the highest age for each person. A directory with two or more titles, directly in the media directory, is a library. With a highest age, a person does not see a film whose age nobody knows. The owner can add that age.
- A sign-in can need a second step: a code from an authenticator app on your phone. Recovery codes help you when you do not have the phone.
- In a browser, a passkey signs you in with your fingerprint, your face or the lock of your device. The browser also offers it in the field for your name. Passkeys need HTTPS and a name for the server. To use them with an app, sign in to the app with a short code.
- A new device can sign in without a password. It shows a short code, and you type the code on a device where you are signed in.
- A PIN keeps the people of a shared device apart. Each person sees their devices and can sign them out.

## The apps

![The iPhone app: the first page, a show and the library](docs/images/phone.jpg)

```
sh scripts/bundle-mac.sh DIRECTORY      makes Bloodshelf.app for the Mac
sh scripts/bundle-ios.sh DIRECTORY      makes Bloodshelf.app for the simulators of iPhone and iPad
```

`scripts/release-mac.sh` makes a disk image for other Macs. It needs a Developer ID certificate and a login for Apple's notary service.

The two apps share their pages, which are in `client/`. The web app is in `web/`. It is made with [blood-web](https://github.com/anomalyco/blood-web), and the server sends it. The app for a real iPhone or iPad needs your own signing identity. [docs/DESIGN.md](docs/DESIGN.md) tells how the pages look and why, and [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) tells where each part of the code is.

## What it cannot do yet

- The web app plays one song at a time: you start the next song yourself. In a playlist of films, you also start the next film. The keys for media on the keyboard of a Mac do not work yet.
- It has no app for a TV, Android, Windows or Linux.
- In the browser, a video does not change your history, and you cannot choose its sound or quality. Firefox does not play MKV files and live TV. The [open issues](https://github.com/seriouslyseriousllc/bloodshelf/issues) tell what this waits for. The apps do all of this.
- Firefox and a server that is too slow to change the pictures show a film with only Dolby Vision (profile 5) with wrong colours. On the Mac, the app shows such a film with normal light, not with HDR.
- A browser does not show the subtitles that are pictures. On an iPhone or iPad, they are not in the small picture above other apps or on a TV with AirPlay.
- A computer that is not fast cannot change interlaced HD recordings while they play. Then a device gets only the original, and a channel that sends interlaced H.264 has no smaller quality.

## Tests

```
sh scripts/check.sh
sh e2e/run.sh
```

`e2e/run.sh` tells which tools it needs.

## License

[MIT](LICENSE). Some parts come from [other projects](THIRD-PARTY-NOTICES.md). The typeface is Instrument Sans, which has the [SIL Open Font License](fonts/OFL.txt).
