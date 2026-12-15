# BalatroPvP

Online multiplayer for Balatro, 2 to 6 players. Everyone plays the same seed, and each ante's boss is a
timed **Versus** round: the highest round score wins and the lowest score loses a heart. The last player
with hearts left wins. Includes 16 PvP jokers, 3 vouchers, a tarot, and in-game chat.

Built on [Lovely 0.10.0](https://github.com/ethangreen-dev/lovely-injector/releases/tag/v0.10.0) only.
No Steamodded needed, and it doesn't support running alongside Steamodded.

## Install

1. Install Lovely 0.10.0:
   - **Windows:** from `lovely-x86_64-pc-windows-msvc.zip`, put `winmm.dll` next to `Balatro.exe`.
   - **Mac:** use `lovely-aarch64-apple-darwin.tar.gz` (Apple Silicon) or `lovely-x86_64-apple-darwin.tar.gz` (Intel),
     following the Lovely release notes.
   - **Linux (Steam/Proton):** use the Windows `winmm.dll`, and set Balatro's launch options to
     `WINEDLLOVERRIDES="winmm=n,b" %command%`.
2. Download this repo (Code → Download ZIP) and put the folder in your Mods folder as `BalatroPVP`:
   - Windows: `%AppData%\Balatro\Mods\BalatroPVP`
   - Mac: `~/Library/Application Support/Balatro/Mods/BalatroPVP`
   - Linux (Proton): `~/.local/share/Steam/steamapps/compatdata/2379780/pfx/drive_c/users/steamuser/AppData/Roaming/Balatro/Mods/BalatroPVP`
3. Launch Balatro. **PvP Mode** appears on the main menu. Pick a display name, then create a room or join
   one with the host's room code.

Everyone in a room needs the same version of the mod. Update by replacing the whole folder.

Normal single-player runs are untouched. Your login is saved in `Balatro/pvp_credentials.json`, outside this
folder. Don't share that file: it is your account.
