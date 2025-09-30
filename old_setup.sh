#!/bin/bash
set -eux 
if [[ $EUID -eq 0 ]]; then
	echo "This musn't be run as root"
	exit 1
fi

if [[ ! -d "$HOME/bootstrap" ]]
then
	echo "I will be creating a working directory in $HOME/bootstrap"
	mkdir "$HOME"/bootstrap
fi

sudo pacman -Syyu --noconfirm \
	&& sudo pacman -S --needed --noconfirm \
	curl \
	base-devel \
	xsel \
	neovim \
	vim \
	rustup \
	fd \
	ripgrep \
	axel \
	shellcheck \
	python-pip \
	nodejs \
	yarn \
	lld \
	npm \
	github-cli \
	go


rustup toolchain install stable nightly
rustup component add rls rust-analysis rust-src clippy-preview rustfmt-preview llvm-tools-preview

if ! command -v paru >/dev/null 2>&1
then
	git clone https://aur.archlinux.org/paru.git "$HOME"/bootstrap/paru
	cd "$HOME"/bootstrap/paru && makepkg -si
fi

cd $HOME/bootstrap


read -p $"Do you want to install rust tools? [Y/n] " -r choice
choice="${choice,,}"
if [[ $choice =~ ^(yes|y| ) ]] || [[ -z $choice ]]
then
	if [[ ! -f $HOME/.cargo/bin/sccache ]]
	then
		cargo install sccache
	fi
	printf "[build]\nrustflags = [\"-C\", \"link-arg=-fuse-ld=lld\"]\nrustc-wrapper = \"$HOME/.cargo/bin/sccache\"" | tee $HOME/.cargo/config.toml
	if [[ ! -f $HOME/.cargo/bin/bat ]]
	then
		cargo install bandwhich bat du-dust exa starship tokei kmon
	fi
	if [[ ! -f $HOME/.cargo/bin/nu ]]
	then
		read -p $"Do you want nushell? [Y/n] " -r choice
		choice="${choice,,}"
		if [[ $choice =~ ^(yes|y| ) ]] || [[ -z $choice ]]
		then
			cargo install --all-features nu 
		fi
	fi
fi

go env -w GO111MODULE=auto
go get -v -u github.com/motemen/gore/cmd/gore
go get -v -u github.com/stamblerre/gocode
go get -v -u golang.org/x/tools/cmd/godoc
go get -v -u golang.org/x/tools/cmd/goimports
go get -v -u golang.org/x/tools/cmd/gorename
go get -v -u golang.org/x/tools/cmd/guru
go get -v -u github.com/cweill/gotests/...
go get -v -u github.com/fatih/gomodifytags
curl -sSfL https://raw.githubusercontent.com/golangci/golangci-lint/master/install.sh | sh -s -- -b $(go env GOPATH)/bin v1.44.2

read -p "Do you want nim? [Y/n]" -r choice
choice="${choice,,}"
if [[ $choice =~ ^(yes|y| ) ]] || [[ -z $choice ]]
then
	export CHOOSENIM_NO_ANALYTICS=1
	curl https://nim-lang.org/choosenim/init.sh -sSf | bash -s - -y
	export PATH=$PATH:$HOME/.nimble/bin
fi


read -p $"Do you want doom-emacs? [Y/n]" -r choice
choice="${choice,,}"
if [[ $choice =~ ^(yes|y| ) ]] || [[ -z $choice ]]
then
	sudo pacman -S emacs
	git clone --depth 1 https://github.com/hlissner/doom-emacs ~/.emacs.d
	~/.emacs.d/bin/doom -y install 
fi

read -p $"Do you want fonts? [Y/n]" -r choice
choice="${choice,,}"
if [[ $choice =~ ^(yes|y| ) ]] || [[ -z $choice ]]
then
	paru -S nerd-fonts-iosevka
fi


git config --global user.name "x0f5c3"
git config --global user.email "x0f5c3@tutanota.com"

read -p $"Do you want Jetbrains Toolbox? [Y/n]" -r choice
choice="${choice,,}"
if [[ $choice =~ ^(yes|y| ) ]] || [[ -z $choice ]]
then
	paru -S jetbrains-toolbox
fi

gh auth login -p ssh -s write:gpg_key -w
