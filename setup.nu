#!/usr/bin/env nu

export def bool_prompt [
    message: string
    --default-yes (-d): bool = true
] -> bool {
    let choices = if $default_yes { "Y/n" } else { "y/N" }
    let response = (input --prompt $"($message) [$choices] " | str trim | str downcase)
    if $response == "" {
        $default_yes
    } else {
        $response in ["y", "yes"]
    }
}

export def ensure_not_root [] -> nothing {
    let uid = (^id -u | into int)
    if $uid == 0 {
        print "This must not be run as root."
        exit 1
    }
}

export def ensure_bootstrap_dir [] -> string {
    let bootstrap_dir = (path join [$env.HOME "bootstrap"])
    if not (path exists $bootstrap_dir) {
        print $"Creating bootstrap working directory at ($bootstrap_dir)"
        mkdir $bootstrap_dir
    }
    $bootstrap_dir
}

export def system_update [] -> nothing {
    print "Updating system packages with pacman..."
    ^sudo pacman -Syyu --noconfirm
}

export def install_base_packages [] -> nothing {
    print "Installing base development packages with pacman..."
    let packages = [
        curl
        base-devel
        xsel
        neovim
        vim
        rustup
        fd
        ripgrep
        axel
        shellcheck
        python-pip
        nodejs
        yarn
        lld
        npm
        github-cli
        go
    ]
    ^sudo pacman -S --needed --noconfirm ...$packages
}

export def rustup_setup [] -> nothing {
    print "Setting up Rust toolchains..."
    ^rustup toolchain install stable nightly
    ^rustup component add rls rust-analysis rust-src clippy-preview rustfmt-preview llvm-tools-preview
}

export def install_paru [...packages: string] -> nothing {
    if (which paru | is-empty) {
        print "paru not found, installing paru..."
        ^sudo pacman -S --needed --noconfirm base-devel git
        let previous_dir = $env.PWD
        let temp_dir = "/tmp/paru"
        if (path exists $temp_dir) {
            rm -rf $temp_dir
        }
        ^git clone https://aur.archlinux.org/paru.git $temp_dir
        cd $temp_dir
        ^makepkg -si --noconfirm
        cd $previous_dir
        rm -rf $temp_dir
    } else {
        print "paru is already installed."
    }

    if not ($packages | is-empty) {
        print $"Installing ($packages | str join ", ") using paru..."
        ^paru -S --noconfirm --needed ...$packages
    }
}

export def ensure_esp_idf_prereqs [] -> nothing {
    let packages = [
        cmake
        ninja
        flex
        bison
        gperf
        python
        python-pip
        python-setuptools
        python-wheel
        python-future
        python-cryptography
        python-pyserial
        ccache
        dfu-util
        libusb
        wget
        unzip
    ]

    print "Installing ESP-IDF build prerequisites..."
    ^sudo pacman -S --needed --noconfirm ...$packages

    print "Ensuring ESP32 debug tools via paru..."
    install_paru "openocd-esp32"
}

export def setup_esp32_toolchains [] -> nothing {
    if not (bool_prompt "Set up ESP32 Rust + C toolchains (esp-idf via espup)?" -d) {
        return
    }

    ensure_esp_idf_prereqs

    print "Installing espup and associated Rust tooling..."
    ^cargo install --locked --force espup
    ^cargo install --locked --force ldproxy
    ^cargo install --locked --force espflash cargo-espflash

    let export_dir = (path join [$env.HOME ".espressif"])
    if not (path exists $export_dir) {
        mkdir $export_dir
    }

    print "Running espup to install ESP-IDF toolchains..."
    with-env { ESPUP_SKIP_UPGRADE_CHECK: "1" } {
        ^espup install --targets "esp32,esp32s3,esp32c3" --overwrite --export-file (path join [$export_dir "export-esp.sh"])
    }

    print $"ESP32 toolchains ready. Add 'source ($export_dir | path join "export-esp.sh")' to your shell init to activate."
}

export def optional_rust_tools [] -> nothing {
    if not (bool_prompt "Do you want to install rust tools?" -d) {
        return
    }

    let cargo_bin = (path join [$env.HOME ".cargo" "bin"])
    if not (path exists (path join [$cargo_bin "sccache"])) {
        ^cargo install sccache
    }

    let config_path = (path join [$env.HOME ".cargo" "config.toml"])
    let sccache_path = (path join [$cargo_bin "sccache"])
    let rust_config = $"[build]\nrustflags = [\"-C\", \"link-arg=-fuse-ld=lld\"]\nrustc-wrapper = \"($sccache_path)\"\n"
    $rust_config | save -f $config_path

    if not (path exists (path join [$cargo_bin "bat"])) {
        ^cargo install bandwhich bat du-dust exa starship tokei kmon
    }

    if not (path exists (path join [$cargo_bin "nu"])) {
        if (bool_prompt "Do you want nushell?" -d) {
            ^cargo install --all-features nu
        }
    }
}

export def go_tooling [] -> nothing {
    print "Configuring Go tooling..."
    ^go env -w GO111MODULE=on

    let modules = [
        "golang.org/x/tools/gopls@latest"
        "github.com/go-delve/delve/cmd/dlv@latest"
        "github.com/go-delve/delve/cmd/dlv-dap@latest"
        "golang.org/x/tools/cmd/goimports@latest"
        "mvdan.cc/gofumpt@latest"
        "golang.org/x/tools/cmd/gorename@latest"
        "golang.org/x/tools/cmd/godoc@latest"
        "github.com/ramya-rao-a/go-outline@latest"
        "github.com/uudashr/gopkgs/v2/cmd/gopkgs@latest"
        "github.com/cweill/gotests/...@latest"
        "github.com/fatih/gomodifytags@latest"
        "github.com/josharian/impl@latest"
        "github.com/haya14busa/goplay/cmd/goplay@latest"
        "github.com/davidrjenni/reftools/cmd/fillstruct@latest"
        "github.com/godoctor/godoctor@latest"
        "honnef.co/go/tools/cmd/staticcheck@latest"
        "github.com/mgechev/revive@latest"
        "github.com/golangci/golangci-lint/cmd/golangci-lint@latest"
        "github.com/rogpeppe/godef@latest"
        "github.com/kisielk/errcheck@latest"
        "github.com/segmentio/golines@latest"
        "github.com/daixiang0/gci@latest"
    ]

    for module in $modules {
        print $"Installing ($module)..."
        ^go install $module
    }
}

export def optional_nim [] -> nothing {
    if not (bool_prompt "Do you want nim?" -d) {
        return
    }

    print "Installing Nim via choosenim..."
    with-env { CHOOSENIM_NO_ANALYTICS: "1" } {
        (^curl https://nim-lang.org/choosenim/init.sh -sSf) | bash -s -- -y
    }

    let nimble_bin = (path join [$env.HOME ".nimble" "bin"])
    let env_paths = ($env.PATH | split row ":")
    if not ($nimble_bin in $env_paths) {
        let-env PATH = $"($env.PATH):($nimble_bin)"
    }
}

export def optional_doom_emacs [] -> nothing {
    if not (bool_prompt "Do you want doom-emacs?" -d) {
        return
    }

    print "Installing Doom Emacs..."
    ^sudo pacman -S --needed --noconfirm emacs
    let emacs_dir = (path join [$env.HOME ".emacs.d"])
    ^git clone --depth 1 https://github.com/hlissner/doom-emacs $emacs_dir
    let doom_bin = (path join [$emacs_dir "bin" "doom"])
    ^($doom_bin) -y install
}

export def optional_fonts [] -> nothing {
    if (bool_prompt "Do you want fonts?" -d) {
        install_paru "nerd-fonts-iosevka"
    }
}

export def configure_git [] -> nothing {
    print "Configuring global git identity..."
    ^git config --global user.name "x0f5c3"
    ^git config --global user.email "x0f5c3@tutanota.com"
}

export def optional_jetbrains_toolbox [] -> nothing {
    if (bool_prompt "Do you want Jetbrains Toolbox?" -d) {
        install_paru "jetbrains-toolbox"
    }
}

export def gh_login [] -> nothing {
    print "Starting GitHub CLI auth flow..."
    ^gh auth login -p ssh -s write:gpg_key -w
}

export def get_tilingshell [] -> nothing {
    let resp = http get https://api.github.com/repos/domferr/tilingshell/releases/latest | from json
    let asset = ($resp.assets | where name == "tilingshell@ferrarodomenico.com.zip")[0]
    let download_url = $asset.browser_download_url
    let digest = $asset.digest | str replace "sha256:" ""
    print $"Downloading tilingshell from ($download_url)"
    let tmp_dir = (mktemp -d)
    http get $download_url --output ($tmp_dir + "/tilingshell.zip")
    let computed_digest = (open -r ($tmp_dir + "/tilingshell.zip") | hash sha256)
    if ($computed_digest != $digest) {
        print $"Checksum verification failed! Expected ($digest) but got ($computed_digest)"
        rm -rf $tmp_dir
        exit 1
    }
    print "Checksum verification passed."
    let extension_dir = (path join [$env.HOME ".local" "share" "gnome-shell" "extensions" "tilingshell@ferrarodomenico.com"])
    if not (path exists $extension_dir) {
        mkdir $extension_dir
    }
    unzip -o ($tmp_dir + "/tilingshell.zip") -d $extension_dir
    /usr/bin/gnome-extensions enable tilingshell@ferrarodomenico.com
    rm -rf $tmp_dir
    print "TilingShell installed successfully."
}

export def main [] -> nothing {
    let original_dir = $env.PWD
    ensure_not_root
    let bootstrap_dir = ensure_bootstrap_dir
    system_update
    install_base_packages
    rustup_setup
    install_paru
    setup_esp32_toolchains
    cd $bootstrap_dir
    optional_rust_tools
    go_tooling
    optional_nim
    optional_doom_emacs
    optional_fonts
    configure_git
    optional_jetbrains_toolbox
    gh_login
    cd $original_dir
}

main