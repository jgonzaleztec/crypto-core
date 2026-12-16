# Shared helpers for scripts/*.sh (meant to be sourced).

# Loads conda even when `conda init` hasn't run (non-interactive shells).
# conda is found from CONDA_ROOT (the install directory, e.g. the Miniforge
# prefix), else from `conda` on the PATH, else from CONDA_EXE (set by conda's
# shell hook). There is no built-in install location.
load_conda() {
    local base="${CONDA_ROOT:-}"
    if [ -z "$base" ] && command -v conda >/dev/null 2>&1; then
        base=$(conda info --base)
    fi
    if [ -z "$base" ] && [ -n "${CONDA_EXE:-}" ]; then
        base=$(cd "$(dirname "$CONDA_EXE")/.." && pwd)
    fi
    if [ -z "$base" ] || [ ! -f "$base/etc/profile.d/conda.sh" ]; then
        echo "ERROR: conda not found. Set CONDA_ROOT to the conda/Miniforge install" >&2
        echo "       directory (the one with etc/profile.d/conda.sh), or put conda on PATH." >&2
        return 1
    fi
    source "$base/etc/profile.d/conda.sh"
}
