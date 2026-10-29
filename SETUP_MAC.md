# Working on the MacBook

Repo: https://github.com/TheFruitDev/GrowAFruit (private)

## Once: get the files (light version, about 3 MB)

The art folders (`3D gen`, `Milestones`, `Seed Images`, about 150 MB) stay on GitHub and are not downloaded. You get the scripts, docs, DEVLOG and Claude's notes.

1. Install Git: open Terminal and run `xcode-select --install` (skip if `git --version` already works).
2. Sign in to GitHub. Easiest is to install **GitHub Desktop** (desktop.github.com) and sign in once; Git on the Mac then uses that login. Or with Homebrew: `brew install gh`, then `gh auth login` and `gh auth setup-git`.
3. Download the light copy into a folder that iCloud/OneDrive does **not** sync (for example `~/Projects`):
   ```bash
   mkdir -p ~/Projects && cd ~/Projects
   git clone --filter=blob:none --sparse https://github.com/TheFruitDev/GrowAFruit.git
   cd GrowAFruit
   git sparse-checkout set --no-cone '/*' '!/3D gen/' '!/Milestones/' '!/Seed Images/'
   ```
   To get an art folder later, ask Claude, or download everything with `git sparse-checkout disable`.
4. Open Claude Code in `~/Projects/GrowAFruit`. It reads `CLAUDE.md`, `DEVLOG.md` and `docs/claude-notes/` automatically.
5. In Roblox Studio on the Mac, open the place and point **Script Sync** at `~/Projects/GrowAFruit/scripts`.

If OneDrive is installed on the Mac, check that it isn't also syncing the Windows `Desktop/Grow a Fruit` folder; that would use the storage you're trying to save.

## Every session (either computer)

1. **Start:** `git pull` (or ask Claude: "pull the latest").
2. Work as usual.
3. **End:** ask Claude to "commit and push", so the other computer gets the changes.

Don't work on both computers at the same time. Script Sync edits files on whichever computer is open, so a forgotten push means the other computer has old scripts.
