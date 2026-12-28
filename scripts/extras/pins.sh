# Pinned third-party Vim plugins and tools shipped with the bundle ("extras").
# Sourced by scripts/fetch-extras.sh.  Every entry: repo, commit, kept paths.
# Our fixes to upstream code live in scripts/extras/patches/<name>/*.patch.
# Configuration and mappings for these plugins live in
# autoload/cavim/extras.vim, not here.
# shellcheck shell=bash

EXTRAS=(lsp vim-easy-align vim-mark vim-ingo-library vim-signify vim-surround vim-repeat vim-vsnip fzf fzf.vim)

declare -A X_REPO=(
  [lsp]=https://github.com/yegappan/lsp
  [vim-easy-align]=https://github.com/junegunn/vim-easy-align
  [vim-mark]=https://github.com/inkarkat/vim-mark
  [vim-ingo-library]=https://github.com/inkarkat/vim-ingo-library
  [vim-signify]=https://github.com/mhinz/vim-signify
  [vim-surround]=https://github.com/tpope/vim-surround
  [vim-repeat]=https://github.com/tpope/vim-repeat
  [vim-vsnip]=https://github.com/hrsh7th/vim-vsnip
  [fzf]=https://github.com/junegunn/fzf
  [fzf.vim]=https://github.com/junegunn/fzf.vim
)

declare -A X_COMMIT=(
  [lsp]=c6bf81c9e28c47fd8b16a358376db447ed4577ae                 # the LSP client (2026-12-08)
  [vim-easy-align]=9815a55dbcd817784458df7a18acacc6f82b1241     # 2.10.0+ (2024-04-13)
  [vim-mark]=a7df60196368cb6a6f510e003046bcb8483dec57           # 3.4.1 (2026-11-04)
  [vim-ingo-library]=244dc3652747300fe83084d94266d180ed21c15a   # 1.049+ (2026-11-14)
  [vim-signify]=e7557022f94270e887cbb391a746c1818e570d7f        # master (2026-10-06)
  [vim-surround]=3d188ed2113431cf8dac77be61b842acb64433d9       # v2.2+ (2022-10-25)
  [vim-repeat]=65846025c15494983dafe5e3b46c8f88ab2e9635         # v1.2+ (2024-07-08)
  [vim-vsnip]=9bcfabea653abdcdac584283b5097c3f8760abaa          # master (2025-10-05)
  [fzf]=c7bf2b8eea25952dd257a466c0afa72faae206fb                # v0.75.0 (Vim plugin part)
  [fzf.vim]=fe5f1fd45418c1a4d905f44a59357008058cc789            # master (2026-11-15)
)

# Paths kept from each repo (everything else, e.g. tests and images, is dropped).
declare -A X_PATHS=(
  [lsp]="autoload doc ftplugin plugin syntax LICENSE README.md"
  [vim-easy-align]="autoload plugin doc README.md"
  [vim-mark]="autoload plugin doc README.md"
  [vim-signify]="autoload plugin doc LICENSE README.md"
  [vim-surround]="plugin doc README.markdown"
  [vim-repeat]="autoload README.markdown"
  [vim-vsnip]="autoload plugin doc ftplugin indent syntax LICENSE README.md"
  [fzf]="plugin doc LICENSE"
  [fzf.vim]="autoload plugin bin doc LICENSE README.md"
)
# vim-ingo-library is 28k lines; vim-mark needs only these 23 modules (the
# function-level closure of what it calls; compat.vim's fallbacks for old
# Vims reference os/option/strdisplaywidth, unreachable on Vim 9).
X_PATHS[vim-ingo-library]="README.md $(printf 'autoload/ingo/%s.vim ' \
  actions area/frompattern cmdargs/pattern collections collections/fromsplit \
  compat dict err escape list list/split msg plugin/persistence pos regexp \
  regexp/collection regexp/deconstruct regexp/length regexp/magic regexp/parse \
  regexp/split version window/iterate)"

# Static x86_64 executables (run on glibc 2.17 / kernel 3.10).
TOOLS=(fzf rg)
declare -A T_URL=(
  [fzf]=https://github.com/junegunn/fzf/releases/download/v0.75.0/fzf-0.75.0-linux_amd64.tar.gz
  [rg]=https://github.com/BurntSushi/ripgrep/releases/download/16.0.0/ripgrep-16.0.0-x86_64-unknown-linux-musl.tar.gz
)
declare -A T_SHA=(
  [fzf]=0d6640f83582d991cf429754baad64b07e3a4e439a6019670f4b91da1314141c
  [rg]=54268ab4643c00a290a29b0086066d64b3f56236dd805ec64629a86f9bd29fd0
)
# Member of the tarball that is the executable.
declare -A T_MEMBER=(
  [fzf]=fzf
  [rg]=ripgrep-16.0.0-x86_64-unknown-linux-musl/rg
)
# Licence files shipped next to each tool (fzf's is in pack/.../opt/fzf).
declare -A T_LICENSES=(
  [fzf]=""
  [rg]="ripgrep-16.0.0-x86_64-unknown-linux-musl/LICENSE-MIT ripgrep-16.0.0-x86_64-unknown-linux-musl/UNLICENSE"
)

# Fonts installed to ~/.fonts by install.sh.  Only the four faces
# gvim uses are kept from the release zip.
FONT_URL=https://github.com/JetBrains/JetBrainsMono/releases/download/v2.304/JetBrainsMono-2.304.zip
FONT_SHA=6f6376c6ed2960ea8a963cd7387ec9d76e3f629125bc33d1fdcd7eb7012f7bbf
FONT_FILES="fonts/ttf/JetBrainsMono-Regular.ttf fonts/ttf/JetBrainsMono-Bold.ttf fonts/ttf/JetBrainsMono-Italic.ttf fonts/ttf/JetBrainsMono-BoldItalic.ttf"
FONT_LICENSES="OFL.txt AUTHORS.txt"
