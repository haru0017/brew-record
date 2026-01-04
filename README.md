# brew-record

A tool that records packages to your Brewfiles after running `brew install`.

## Usage

```sh
$ brew-record install htop  # Install package and select which Brewfile to record to
```

When you run `brew-record install`, it executes `brew install` and then prompts you to select which Brewfile to update:

```
Installing htop...
==> Downloading...
==> Installing htop
========================================
Record to:
  1) base - Essential packages
  2) work - Work environment packages  
  3) skip
========================================
Select (1-3): 
```

## Installation

```console
$ brew install haru0017/tap/brew-record
```

Requires macOS with Homebrew and Ruby 2.6+ (included in macOS).

## Configuration

Create `~/.config/brew-record/config.yml` with your Brewfile targets:

```yaml
targets:
  base:
    path: ~/dotfiles/Brewfile
    description: Essential packages
  work:
    path: ~/work/Brewfile
    description: Work environment packages
```

Each target needs:
- `path`: Path to the Brewfile (will be created if it doesn't exist)
- `description`: Optional description shown in the selection prompt

## Recommended Setup

Add this function to your `~/.zshrc` to automatically use `brew-record` for package installations:

```zsh
# Replace brew install with brew-record install
brew() {
  if [[ "$1" == "install" && "$#" -gt 1 ]]; then
    command brew-record "$@"
  else
    command brew "$@"
  fi
}
```

After adding this, `brew install htop` will automatically run `brew-record install htop`.

## License

MIT
