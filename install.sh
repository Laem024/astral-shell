#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

mode=${1:-install}
[[ $# -le 1 ]] || { printf 'Usage: %s [install|update]\n' "$0" >&2; exit 1; }
case $mode in
  install|update) ;;
  *) printf 'Usage: %s [install|update]\n' "$0" >&2; exit 1 ;;
esac

source "$PROJECT_ROOT/scripts/cleanup-install.sh"
astral_install_begin
install_scratch=$ASTRAL_INSTALL_WORKDIR
finish_install() {
  local result=$?
  trap - EXIT
  if ! bash "$PROJECT_ROOT/scripts/cleanup-install.sh" "$install_scratch"; then
    printf 'Installation scratch cleanup failed: %s\n' "$install_scratch" >&2
    if (( result == 0 )); then result=1; fi
  fi
  exit "$result"
}
trap finish_install EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Start from a clean terminal so earlier commands and package-manager output
# never mix with the installation prompts.
if [[ -t 1 && ${TERM:-} != dumb ]]; then
  printf '\033[H\033[2J'
fi

# Add modules here; invoke them with Bash so they need no executable permission.
bash "$PROJECT_ROOT/scripts/install-packages.sh" "$PROJECT_ROOT" "$mode"
bash "$PROJECT_ROOT/scripts/enable-services.sh"

config_applications=(hyprland quickshell monitor fish gtk-3.0 gtk-4.0 kitty qt5ct qt6ct xdg-desktop-portal xfce4)
declare -a selected_configurations=() config_options=()
if [[ -t 0 && -t 1 ]]; then
  printf '\nSelect the configurations to install or update. Choose no to leave an existing configuration untouched.\n'
  for application in "${config_applications[@]}"; do
    read -r -p "Install/update $application configuration? [Y/n]: " selection || selection=Y
    case $selection in
      n|N|no|No|NO) printf 'Skipped %s configuration.\n' "$application" ;;
      *) selected_configurations+=("$application") ;;
    esac
  done
else
  selected_configurations=("${config_applications[@]}")
fi

if ((${#selected_configurations[@]})); then
  # Configuration backups are optional. Non-interactive runs keep the default
  # (backup enabled) so scripts and tests never wait for input.
  if [[ -t 0 && -t 1 ]]; then
    read -r -p 'Back up selected existing configurations before applying? [Y/n]: ' backup_answer || backup_answer=Y
    case $backup_answer in
      n|N|no|No|NO)
        config_options=(--no-backup)
        printf 'Proceeding without a configuration backup; matching project files will be overwritten.\n'
        ;;
    esac
  fi
  for application in "${selected_configurations[@]}"; do
    bash "$PROJECT_ROOT/scripts/manage-configs.sh" apply "$application" "${config_options[@]}"
  done
else
  printf 'No configurations selected; existing configuration files were left untouched.\n'
fi
bash "$PROJECT_ROOT/scripts/install-keyd.sh"
bash "$PROJECT_ROOT/scripts/install-sddm.sh" "$mode"
# Power helpers must follow dotfile installation: caffeine cancellation uses it.
bash "$PROJECT_ROOT/scripts/install-power.sh" "$mode"
