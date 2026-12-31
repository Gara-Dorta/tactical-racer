# <img src="icon.svg" width="56" align="center" alt="Tactical Racer icon"> Tactical Racer

A turn-based, board-game style racing game in 3D. Roll the dice, pick a square, and make your petrol
last: up to 8 drivers, human or bot, race on a circuit laid out like a board game, at one
computer or online with friends.

<p align="center"><img src="docs/images/screenshot.png" width="60%" alt="A race on Volcano Bay: the purple car's move choices are lit up on the track"></p>

The game is in English and Spanish. The rules, controls and settings are in
[HOW_TO_PLAY.md](HOW_TO_PLAY.md).

## Download

Download the latest build for your system from the
[releases page](https://github.com/Gara-Dorta/tactical-racer/releases). Nothing else needs
installing; it runs on 64-bit Linux and Windows.

- Linux, with [Flatpak](https://flatpak.org/setup/): download `tactical-racer-<version>.flatpak` and
  install it with `flatpak install --user tactical-racer-<version>.flatpak`; the game is then in
  your app menu (if you have only just installed Flatpak, log out and back in first). Flatpak
  fetches what the game needs from Flathub. To update, install the next release's file the same way.
- Linux, without Flatpak: unpack `tactical-racer-<version>-linux.tar.gz` and run
  `./tactical-racer-<version>.x86_64`.
- Windows: unzip `tactical-racer-<version>-windows.zip` and run the `.exe`. It is not code-signed,
  so Windows SmartScreen warns the first time; choose More info > Run anyway.

To run it from source, test it or build it yourself, see [DEVELOPMENT.md](DEVELOPMENT.md).

## Credits and license

Made by Gara Dorta. Based on Gustavo Dorta Dorta's racing board game.

Additional design of the board game: Roberto Padrón Velazques, Miguel Placencia Arteaga and Santi Izquierdo Herrera.

The source code is released under the GNU GPL v3 ([LICENSE](LICENSE)) and the assets made for the
game under CC BY-NC-SA 4.0 ([LICENSE-ASSETS.md](LICENSE-ASSETS.md)); the music credits are in
[`assets/audio/music/CREDITS.md`](assets/audio/music/CREDITS.md) and those of the recorded sound
effects in [`assets/audio/sfx/CREDITS.md`](assets/audio/sfx/CREDITS.md).
