# Shared helpers for scripts/*.sh (meant to be sourced).

# Loads conda even when it isn't on PATH (non-interactive shell or no `conda init`).
load_conda() {
    local base=""
    if command -v conda >/dev/null 2>&1; then
        base=$(conda info --base)
    else
        for d in "${CONDA_PREFIX_1:-}" "$HOME/miniforge3" "$HOME/mambaforge" "$HOME/miniconda3" "$HOME/anaconda3" /opt/conda; do
            [ -n "$d" ] && [ -f "$d/etc/profile.d/conda.sh" ] && { base=$d; break; }
        done
    fi
    [ -n "$base" ] || { echo "ERROR: conda not found (install Miniforge in ~/miniforge3)" >&2; return 1; }
    source "$base/etc/profile.d/conda.sh"
}
