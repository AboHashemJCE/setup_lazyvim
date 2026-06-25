#!/usr/bin/env bash
# =============================================================================
#  setup_lazyvim.sh — One-shot LazyVim installer for Ubuntu (exam-ready)
#  Installs: Neovim (latest), LazyVim, clang-format, clangd LSP, a Nerd Font,
#            lazygit, ripgrep, fd, fzf, node (for eslint/efm), and a nice theme.
#
#  Usage:
#    chmod +x setup_lazyvim.sh
#    ./setup_lazyvim.sh
#
#  Safe to re-run — existing configs are backed up, not deleted.
# =============================================================================

set -euo pipefail

# ── Colors ───────────────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
RESET='\033[0m'

log() { echo -e "${GREEN}[✔]${RESET} $*"; }
info() { echo -e "${CYAN}[…]${RESET} $*"; }
warn() { echo -e "${YELLOW}[!]${RESET} $*"; }
die() {
    echo -e "${RED}[✘]${RESET} $*" >&2
    exit 1
}

echo -e "\n${BOLD}${CYAN}══════════════════════════════════════════${RESET}"
echo -e "${BOLD}  LazyVim Exam Setup — Ubuntu Edition${RESET}"
echo -e "${BOLD}${CYAN}══════════════════════════════════════════${RESET}\n"

# ── Check we are on Linux ────────────────────────────────────────────────────
[[ "$OSTYPE" == "linux-gnu"* ]] || die "This script is for Linux/Ubuntu only."

# ── Backup existing Neovim config ───────────────────────────────────────────
backup_if_exists() {
    local path="$1"
    if [[ -e "$path" ]]; then
        local bak="${path}.bak_$(date +%s)"
        warn "Backing up existing $(basename "$path") → $bak"
        mv "$path" "$bak"
    fi
}

backup_if_exists "$HOME/.config/nvim"
backup_if_exists "$HOME/.local/share/nvim"
backup_if_exists "$HOME/.local/state/nvim"
backup_if_exists "$HOME/.cache/nvim"

# ── System packages ──────────────────────────────────────────────────────────
info "Updating apt and installing dependencies…"
sudo apt-get update -qq
sudo apt-get install -y --no-install-recommends \
    git curl wget unzip tar \
    build-essential cmake \
    clang clang-format clangd \
    ripgrep fd-find fzf \
    python3 python3-pip \
    xclip xsel \
    2>/dev/null || true

# fd-find ships as 'fdfind' on Ubuntu — make an alias
if command -v fdfind &>/dev/null && ! command -v fd &>/dev/null; then
    mkdir -p "$HOME/.local/bin"
    ln -sf "$(command -v fdfind)" "$HOME/.local/bin/fd"
    # Make sure ~/.local/bin is in PATH for this session
    export PATH="$HOME/.local/bin:$PATH"
fi

log "System packages installed."

# ── Node.js (for eslint / efm-langserver) ───────────────────────────────────
if ! command -v node &>/dev/null; then
    info "Installing Node.js LTS via NodeSource…"
    curl -fsSL https://deb.nodesource.com/setup_lts.x | sudo -E bash - -qq
    sudo apt-get install -y nodejs 2>/dev/null
    log "Node.js $(node --version) installed."
else
    log "Node.js already present: $(node --version)"
fi

# Install eslint globally so Mason/efm can find it
if ! command -v eslint &>/dev/null; then
    info "Installing eslint globally…"
    sudo npm install -g eslint 2>/dev/null || npm install -g eslint
fi

# ── Neovim (latest stable via GitHub release) ────────────────────────────────
install_neovim() {
    info "Installing latest stable Neovim…"
    local tmp
    tmp=$(mktemp -d)
    local url
    url=$(curl -fsSL https://api.github.com/repos/neovim/neovim/releases/latest |
        grep -o '"browser_download_url": "[^"]*nvim-linux-x86_64\.tar\.gz"' |
        head -1 | cut -d'"' -f4)

    # Fallback to known stable URL if API rate-limited
    [[ -z "$url" ]] && url="https://github.com/neovim/neovim/releases/latest/download/nvim-linux-x86_64.tar.gz"

    wget -q --show-progress -O "$tmp/nvim.tar.gz" "$url"
    tar -xzf "$tmp/nvim.tar.gz" -C "$tmp"
    sudo install -Dm755 "$tmp"/nvim-linux-x86_64/bin/nvim /usr/local/bin/nvim
    sudo cp -r "$tmp"/nvim-linux-x86_64/lib /usr/local/
    sudo cp -r "$tmp"/nvim-linux-x86_64/share/nvim /usr/local/share/
    rm -rf "$tmp"
    log "Neovim $(nvim --version | head -1) installed."
}

if command -v nvim &>/dev/null; then
    NVIM_VERSION=$(nvim --version | head -1 | grep -oP '\d+\.\d+' | head -1)
    NVIM_MAJOR=$(echo "$NVIM_VERSION" | cut -d. -f1)
    NVIM_MINOR=$(echo "$NVIM_VERSION" | cut -d. -f2)
    if ((NVIM_MAJOR > 0 || NVIM_MINOR >= 9)); then
        log "Neovim $(nvim --version | head -1) already satisfies requirement (≥ 0.9)."
    else
        warn "Neovim version too old — reinstalling…"
        install_neovim
    fi
else
    install_neovim
fi

# ── lazygit ──────────────────────────────────────────────────────────────────
if ! command -v lazygit &>/dev/null; then
    info "Installing lazygit…"
    LAZYGIT_VERSION=$(curl -fsSL https://api.github.com/repos/jesseduffield/lazygit/releases/latest |
        grep -Po '"tag_name": *"v\K[^"]*' || echo "0.44.1")
    local_tmp=$(mktemp -d)
    curl -fsSLo "$local_tmp/lazygit.tar.gz" \
        "https://github.com/jesseduffield/lazygit/releases/download/v${LAZYGIT_VERSION}/lazygit_${LAZYGIT_VERSION}_Linux_x86_64.tar.gz"
    tar -xzf "$local_tmp/lazygit.tar.gz" -C "$local_tmp" lazygit
    sudo install -Dm755 "$local_tmp/lazygit" /usr/local/bin/lazygit
    rm -rf "$local_tmp"
    log "lazygit installed."
else
    log "lazygit already present."
fi

# ── Nerd Font (JetBrainsMono — great for code) ───────────────────────────────
install_font() {
    info "Installing JetBrainsMono Nerd Font (required for icons)…"
    local font_dir="$HOME/.local/share/fonts"
    mkdir -p "$font_dir"
    local tmp
    tmp=$(mktemp -d)
    curl -fsSLo "$tmp/JetBrainsMono.zip" \
        "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip"
    unzip -q "$tmp/JetBrainsMono.zip" -d "$font_dir/JetBrainsMono" '*.ttf'
    fc-cache -f "$font_dir" 2>/dev/null || true
    rm -rf "$tmp"
    log "JetBrainsMono Nerd Font installed. Set it in your terminal preferences."
}

FONT_CHECK="$HOME/.local/share/fonts/JetBrainsMono"
if [[ ! -d "$FONT_CHECK" ]]; then
    install_font
else
    log "JetBrainsMono Nerd Font already present."
fi

# ── LazyVim starter config ───────────────────────────────────────────────────
info "Cloning LazyVim starter config…"
git clone --depth 1 https://github.com/LazyVim/starter "$HOME/.config/nvim"
rm -rf "$HOME/.config/nvim/.git"
log "LazyVim starter config ready."

# ── Custom plugin: C/C++ tooling + theme ────────────────────────────────────
PLUGINS_DIR="$HOME/.config/nvim/lua/plugins"
mkdir -p "$PLUGINS_DIR"

# ── 1. Colorscheme (Catppuccin Mocha — easy on the eyes) ────────────────────
cat >"$PLUGINS_DIR/colorscheme.lua" <<'EOF'
-- Pretty dark theme with soft pastels — easy to read for long exam sessions
return {
  {
    "catppuccin/nvim",
    name = "catppuccin",
    priority = 1000,
    opts = {
      flavour = "mocha",          -- mocha | macchiato | frappe | latte
      transparent_background = false,
      integrations = {
        cmp = true,
        gitsigns = true,
        nvimtree = true,
        treesitter = true,
        mason = true,
        which_key = true,
        indent_blankline = { enabled = true },
        mini = { enabled = true },
      },
    },
    config = function(_, opts)
      require("catppuccin").setup(opts)
      vim.cmd.colorscheme("catppuccin")
    end,
  },
}
EOF

# ── 2. C / C++ LSP, formatting and linting ───────────────────────────────────
cat >"$PLUGINS_DIR/c_cpp.lua" <<'EOF'
-- C/C++ support: clangd LSP, clang-format on save, and optional cmake tools
return {
  -- Tell Mason to auto-install these tools
  {
    "williamboman/mason.nvim",
    opts = function(_, opts)
      opts.ensure_installed = opts.ensure_installed or {}
      vim.list_extend(opts.ensure_installed, {
        "clangd",       -- C/C++ language server
        "clang-format", -- formatter
        "cpptools",     -- DAP debugger (optional but handy)
      })
    end,
  },

  -- Configure clangd as the LSP for C/C++
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        clangd = {
          cmd = {
            "clangd",
            "--background-index",
            "--clang-tidy",
            "--header-insertion=iwyu",
            "--completion-style=detailed",
            "--function-arg-placeholders",
          },
          init_options = {
            usePlaceholders = true,
            completeUnimported = true,
            clangdFileStatus = true,
          },
        },
      },
    },
  },

  -- Auto-format C/C++ files with clang-format on save
  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = {
        c   = { "clang_format" },
        cpp = { "clang_format" },
      },
      format_on_save = {
        timeout_ms = 1500,
        lsp_fallback = true,
      },
    },
  },

  -- Linting via nvim-lint (clang-tidy warnings in the gutter)
  {
    "mfussenegger/nvim-lint",
    opts = {
      linters_by_ft = {
        c   = { "clangtidy" },
        cpp = { "clangtidy" },
      },
    },
  },
}
EOF

# ── 3. ESLint for JavaScript/TypeScript ─────────────────────────────────────
cat >"$PLUGINS_DIR/eslint.lua" <<'EOF'
-- ESLint integration for JS/TS (in case the exam touches web code)
return {
  {
    "williamboman/mason.nvim",
    opts = function(_, opts)
      opts.ensure_installed = opts.ensure_installed or {}
      vim.list_extend(opts.ensure_installed, {
        "eslint-lsp",
        "prettierd",  -- also formats JS/TS/HTML/CSS nicely
      })
    end,
  },

  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = {
        javascript  = { "prettierd" },
        typescript  = { "prettierd" },
        json        = { "prettierd" },
      },
    },
  },

  -- LazyVim ships eslint as an extras — enable it
  { import = "lazyvim.plugins.extras.linting.eslint" },
}
EOF

# ── 4. Visual quality-of-life tweaks ─────────────────────────────────────────
cat >"$PLUGINS_DIR/ui_extras.lua" <<'EOF'
-- Extra UI goodies: indent guides, color highlighting, smooth scrolling
return {
  -- Coloured indent guides
  {
    "lukas-reineke/indent-blankline.nvim",
    opts = {
      indent = { char = "│", highlight = "IblIndent" },
      scope  = { char = "│", highlight = "IblScope" },
    },
  },

  -- Highlight hex colours inline (#ff6688, rgb(), etc.)
  {
    "NvChad/nvim-colorizer.lua",
    event = "BufReadPre",
    config = function()
      require("colorizer").setup({ filetypes = { "*" } })
    end,
  },

  -- Smooth scrolling
  {
    "karb94/neoscroll.nvim",
    event = "VeryLazy",
    config = function()
      require("neoscroll").setup({ mappings = { "<C-u>", "<C-d>", "<C-b>", "<C-f>" } })
    end,
  },

  -- Show LSP progress in the bottom-right
  {
    "j-hui/fidget.nvim",
    event = "LspAttach",
    opts  = {},
  },
}
EOF

# ── 5. Extra options (line numbers, tab size, etc.) ──────────────────────────
cat >"$HOME/.config/nvim/lua/config/options.lua" <<'EOF'
-- Personal options (loaded after LazyVim defaults)
local opt = vim.opt

opt.relativenumber = true   -- relative line numbers (great for motions)
opt.number         = true   -- also show absolute number on current line
opt.tabstop        = 4      -- 4-space tabs (common in C courses)
opt.shiftwidth     = 4
opt.expandtab      = true
opt.cursorline     = true   -- highlight current line
opt.scrolloff      = 8      -- keep 8 lines visible above/below cursor
opt.colorcolumn    = "80"   -- vertical ruler at 80 chars
opt.wrap           = false  -- no line wrapping
opt.signcolumn     = "yes"  -- always show sign column (no layout shift)
opt.termguicolors  = true

-- Remember last cursor position
vim.api.nvim_create_autocmd("BufReadPost", {
  callback = function()
    local mark = vim.api.nvim_buf_get_mark(0, '"')
    local lcount = vim.api.nvim_buf_line_count(0)
    if mark[1] > 0 and mark[1] <= lcount then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})
EOF

log "Custom plugin configs written."

# ── 6. blink.cmp — autocomplete tuned for C/C++ + LSP ───────────────────────
cat >"$PLUGINS_DIR/autocomplete.lua" <<'EOF'
-- blink.cmp: LazyVim's built-in completion engine, tuned for C/C++ work
-- Docs: https://cmp.saghen.dev
return {
  {
    "saghen/blink.cmp",
    opts = {
      -- Completion triggering behaviour
      completion = {
        trigger = {
          -- Show completions after typing any letter, dot, or '->'
          show_on_insert_on_trigger_character = true,
        },
        -- Accept with <Tab>, cycle with <Tab>/<S-Tab>
        accept = { auto_brackets = { enabled = true } },
        -- Show a nice ghost-text preview of the first item
        ghost_text = { enabled = true },
        menu = {
          -- Show a max of 12 items (enough without crowding the screen)
          max_height = 12,
          -- Show kind icons (function, variable, class, etc.)
          draw = {
            columns = {
              { "label",     "label_description", gap = 1 },
              { "kind_icon", "kind",               gap = 1 },
            },
          },
        },
        -- Auto-show docs for the selected item
        documentation = {
          auto_show = true,
          auto_show_delay_ms = 200,
        },
      },

      -- Source priority: LSP first, then snippets, path, buffer
      sources = {
        default = { "lsp", "snippets", "path", "buffer" },
        providers = {
          lsp = {
            -- Score boost so LSP results always beat buffer words
            score_offset = 10,
            -- Don't show plain text completions from LSP (too noisy)
            fallbacks = { "buffer" },
          },
          buffer = {
            -- Only search in visible buffers to stay fast
            opts = { get_bufnrs = function()
              return vim.tbl_filter(function(b)
                return vim.bo[b].buftype == ""
              end, vim.api.nvim_list_bufs())
            end },
          },
        },
      },

      -- Key mappings
      keymap = {
        preset = "default",       -- <C-space> triggers, <CR> confirms
        ["<Tab>"]   = { "select_next", "snippet_forward", "fallback" },
        ["<S-Tab>"] = { "select_prev", "snippet_backward", "fallback" },
        ["<CR>"]    = { "accept", "fallback" },
        ["<C-e>"]   = { "cancel" },
        ["<C-d>"]   = { "scroll_documentation_down", "fallback" },
        ["<C-u>"]   = { "scroll_documentation_up",   "fallback" },
      },

      -- Show a small icon for each completion kind
      appearance = {
        use_nvim_cmp_as_default = false,
        nerd_font_variant = "mono",
      },
    },
  },
}
EOF

# ── Fix provider warnings: install neovim npm and pip packages ───────────────
info "Installing 'neovim' npm package (fixes Node provider warning)…"
npm install -g neovim 2>/dev/null || sudo npm install -g neovim 2>/dev/null ||
    warn "Could not install neovim npm package — run 'npm install -g neovim' manually."

info "Installing 'pynvim' pip package (fixes Python provider warning)…"
pip3 install --user --break-system-packages pynvim 2>/dev/null ||
    pip3 install --user pynvim 2>/dev/null ||
    warn "Could not install pynvim — run 'pip3 install --user pynvim' manually."

# ── Write a .clang-format to home dir (project default) ──────────────────────
cat >"$HOME/.clang-format" <<'EOF'
BasedOnStyle: LLVM
IndentWidth: 4
TabWidth: 4
UseTab: Never
ColumnLimit: 80
BreakBeforeBraces: Attach
SpaceAfterCStyleCast: false
EOF
log ".clang-format default written to $HOME/.clang-format"

# ── Done! ────────────────────────────────────────────────────────────────────
echo ""
echo -e "${BOLD}${GREEN}══════════════════════════════════════════${RESET}"
echo -e "${BOLD}  All done! 🎉${RESET}"
echo -e "${BOLD}${GREEN}══════════════════════════════════════════${RESET}"
echo ""
echo -e "  ${BOLD}Next steps:${RESET}"
echo -e "  1. ${CYAN}Set your terminal font${RESET} to ${BOLD}JetBrainsMono Nerd Font${RESET}"
echo -e "     (terminal → Preferences → Font)"
echo -e "  2. Run ${BOLD}nvim${RESET} — LazyVim will auto-install all plugins on first launch."
echo -e "     Wait for the progress bar to finish, then restart nvim."
echo -e "  3. Inside nvim, run ${BOLD}:MasonInstall clangd clang-format${RESET} if prompted."
echo -e "  4. ${BOLD}:LazyHealth${RESET} to verify everything is green."
echo ""
echo -e "  ${BOLD}Key bindings reminder:${RESET}"
echo -e "  ${CYAN}<Space>e${RESET}   — file explorer        ${CYAN}<Space>ff${RESET} — find file"
echo -e "  ${CYAN}<Space>gg${RESET}  — lazygit              ${CYAN}<Space>ca${RESET} — code action"
echo -e "  ${CYAN}gd${RESET}         — go to definition     ${CYAN}K${RESET}         — hover docs"
echo -e "  ${CYAN}<Space>cf${RESET}  — format file          ${CYAN}]d${RESET}        — next diagnostic"
echo ""
echo -e "  ${BOLD}Autocomplete (blink.cmp):${RESET}"
echo -e "  ${CYAN}<Tab>/<S-Tab>${RESET} — cycle completions     ${CYAN}<CR>${RESET}      — confirm"
echo -e "  ${CYAN}<C-Space>${RESET}    — trigger manually      ${CYAN}<C-e>${RESET}      — dismiss"
echo -e "  ${CYAN}<C-d>/<C-u>${RESET}  — scroll docs popup"
echo ""
