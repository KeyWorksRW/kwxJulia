# Main module for kwxJulia - Julia bindings for wxWidgets via kwxFFI
module WxWidgets

using Libdl
using Artifacts

# ---------------------------------------------------------------- generated FFI
# Raw ccall layer.  Every generated file below references `KwxFFI`, so this
# module must be created first.
include(joinpath(@__DIR__, "..", "wx", "KwxFFI_gen.jl"))
using .KwxFFI

# Generated runtime layer.  Order is fixed by kwxgen:
#   types_gen.jl    - abstract roots, wxEvent and `_wx_wrap`
#   wxstring_gen.jl - wxString lifecycle plus `_wx_take_cstring`/`_wx_take_wxstring`
#   wx_idiomatic_gen.jl - one file per class, all methods on the generated structs
include(joinpath(@__DIR__, "..", "wx", "types_gen.jl"))
include(joinpath(@__DIR__, "..", "wx", "wxstring_gen.jl"))
include(joinpath(@__DIR__, "..", "wx", "wx_idiomatic_gen.jl"))

# ------------------------------------------------------------ app lifecycle
# kwxgen generates every widget type, constructor, accessor, sizer operation and
# event primitive (wx/), and `generate-app` emits the application layer there as
# well: wx_app_gen.jl owns the kwxApp_* lifecycle (run_app/exit_app, backed by
# the kwxFFI bridge (`include/kwxapp_host.h`)) and wx_events_gen.jl owns the
# Julia event bridge over the generated wxClosure / Base.bind surface.  src/
# therefore contains no hand-written Julia; it only wires the generated files
# together.
include(joinpath(@__DIR__, "..", "wx", "wx_app_gen.jl"))
include(joinpath(@__DIR__, "..", "wx", "wx_events_gen.jl"))

# --- Exports ---
# KwxFFI submodule (for constants, events, and raw FFI access)
export KwxFFI
# Application lifecycle
export run_app, exit_app, set_top_window, set_exit_on_frame_delete
# Julia event bridge over the generated wxClosure / Base.bind surface
export wx_connect!, wx_disconnect!

# Every other exported name (wxFrame, wxButton, set_status_text!, add_window!,
# the sizer types, ...) comes from wx/wx_exports_gen.jl, which is included by
# wx/wx_idiomatic_gen.jl and is the authoritative public surface.

"""
Module initialization - adds the kwxJuliaFFI DLL directory to the library
search path. Called automatically when the module is first loaded.

A locally built DLL (`bin/Release/kwxJuliaFFI.dll`) takes precedence so
source checkouts work without a published artifact; otherwise the artifact
recorded in `Artifacts.toml` (installed by `Pkg`) is used.
"""
const _ARTIFACTS_TOML = normpath(joinpath(@__DIR__, "..", "Artifacts.toml"))
const _LIBFILE = Sys.iswindows() ? "kwxJuliaFFI.dll" : "libkwxJuliaFFI." * Libdl.dlext

function __init__()
    dlldir = normpath(joinpath(@__DIR__, "..", "bin", "Release"))
    if !isfile(joinpath(dlldir, _LIBFILE)) && isfile(_ARTIFACTS_TOML)
        h = artifact_hash("kwxJuliaFFI", _ARTIFACTS_TOML)
        if h !== nothing && artifact_exists(h)
            dlldir = artifact_path(h)
        end
    end
    if !isfile(joinpath(dlldir, _LIBFILE))
        error("WxWidgets: $_LIBFILE was not found in $dlldir. " *
              "Build the native library (it lands in bin/Release) or install " *
              "the published artifact for this platform.")
    end
    if !(dlldir in Libdl.DL_LOAD_PATH)
        pushfirst!(Libdl.DL_LOAD_PATH, dlldir)
    end
end

end # module WxWidgets
