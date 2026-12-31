# Mismatch

A Balatro mod that scrambles art, sounds, card values and more into intentional, funny chaos. Title-screen letters on your Jokers are a feature.

By **Hansdev**

> **Status: prototype.** An early PC version ran in game. Version 0.3.0, including the EVERYTHING profile, and the handheld version are untested.

## Profiles

| Profile | What gets mismatched |
|---|---|
| **Mild** | Textures, sounds, music |
| **Chaos** (default) | Mild, plus card values and text |
| **EVERYTHING** | Chaos, plus card names, suits, prices and background colours |

Toggle any category to make a Custom mix. You can also reroll the chaos or disable it.

## Install (PC)

Needs Balatro 1.0.1o, [Lovely](https://github.com/ethangreen-dev/lovely-injector) and [Steamodded](https://github.com/Steamodded/smods) 26.829.0 or newer. Cryptid and Amulet are not required.

1. Back up your save, or use a spare profile.
2. Download the files from the PC folder.
3. Copy `Mismatch.json`, `config.lua` and `main.lua` into `%AppData%\Balatro\Mods\Mismatch`.
4. Restart the game, then open **Mods > Mismatch > Config**.

## Handheld (PortMaster, experimental)

Textures, sounds, music, card values, text and more. Hold Select + Y to change profile, or Select + X to reroll. Tested on the RG35XX Pro (Knulli).
Should work on most handhelds. Feel free to let me know if it works on your setup.
1. Run the normal PortMaster Balatro once, then quit.
2. Download the files from the Lite folder.
3. Copy the game file from `roms/ports/balatro` to your computer and keep a spare.
4. Put it in the `lite` folder and run `python install.py Balatro`.
5. Copy it back to the handheld.

Undo with `python install.py Balatro --remove`, then copy the file back.

## Known limitations

- Joker abilities, fonts and most description text stay normal.
- Scores and unlocks earned with Mismatch still count on your profile.
- Changed prices can persist in a saved run.
- Compatibility with other mods is not guaranteed.

## Reporting bugs

Open an issue with your profile, mod list and the error screen. On PC, include the newest log from `Mods/lovely/log`.

## License

MIT for the mod's code. Balatro belongs to its creators; this unofficial mod includes no game files.
<img width="1919" height="1078" alt="Screenshot 2026-12-31 145221" src="https://github.com/user-attachments/assets/9c4f790b-ee52-4885-9668-dbfe491dc2e5" />
<img width="1919" height="1079" alt="Screenshot 2026-12-31 143508" src="https://github.com/user-attachments/assets/a29246ad-c9ad-43df-b810-5da09dcba9c3" />
<img width="1919" height="1079" alt="Screenshot 2026-12-31 145128" src="https://github.com/user-attachments/assets/bbd3567b-248a-48e8-91f1-ab438576e02f" />


## AI disclosure

The code and documentation for Mismatch were written with Claude, an AI by Anthropic, based on my ideas and direction. Parts of it are untested, as noted above.
