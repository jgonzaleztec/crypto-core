# Funciones comunes para scripts/*.sh (se usa con `source`).

# Carga conda aunque no esté en el PATH (shell no interactivo o sin `conda init`).
load_conda() {
    local base=""
    if command -v conda >/dev/null 2>&1; then
        base=$(conda info --base)
    else
        for d in "${CONDA_PREFIX_1:-}" "$HOME/miniforge3" "$HOME/mambaforge" "$HOME/miniconda3" "$HOME/anaconda3" /opt/conda; do
            [ -n "$d" ] && [ -f "$d/etc/profile.d/conda.sh" ] && { base=$d; break; }
        done
    fi
    [ -n "$base" ] || { echo "ERROR: no encuentro conda (instale Miniforge en ~/miniforge3)" >&2; return 1; }
    source "$base/etc/profile.d/conda.sh"
}
