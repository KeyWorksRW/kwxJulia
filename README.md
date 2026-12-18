# kwxJulia

Julia language bindings for [wxWidgets](https://www.wxwidgets.org/) via [kwxFFI](https://github.com/KeyWorksRW/kwxFFI), enabling cross-platform GUI applications that render with native controls on Windows, macOS, and Linux.

The Julia package name is `WxWidgets` — use `using WxWidgets` to load it.

## ⚠️ Warning: Not Production Ready

**Do not use this Julia/wxWidgets interface in production.**

- The kwxFFI ABI interface is **not stable** and can change without warning.
- Very little testing has been done, and won't be until late Q2 of 2026.
- API surface may change as idioms are refined.

## Overview

kwxJulia is generated code.  `kwxgen` emits the entire wxWidgets surface into
`wx/`, and `kwxgen generate-app` emits the application layer there as well;
there is no hand-written Julia.

1. **Raw FFI** (`wx/KwxFFI_gen.jl`) — auto-generated `ccall` declarations mapping directly to the kwxFFI C DLL exports. All pointers are `Ptr{Cvoid}`.
2. **Generated runtime** (`wx/types_gen.jl`, `wx/wxstring_gen.jl`, `wx/wx_structs_gen.jl`, `wx/wx_idiomatic_gen.jl`) — the abstract type hierarchy, `wxString` lifecycle, `_wx_wrap`, and the per-class structs with their full constructor and method set. `wx/wx_exports_gen.jl` exports the whole public surface.
3. **Application layer** (`wx/wx_app_gen.jl`, `wx/wx_events_gen.jl`) — emitted by `generate-app`: the GUI lifecycle (`run_app`, `exit_app`, `set_top_window`), backed by the kwxFFI bridge (`include/kwxapp_host.h`), and the event bridge that turns a Julia handler into a generated `wxClosure`.

Users work with the generated class API.  The FFI layer (`KwxFFI` submodule) is exported for direct access to constants and event types.

## Quick Example

```julia
push!(LOAD_PATH, joinpath(@__DIR__, ".."))
using WxWidgets

run_app(app_name="Hello World") do
    frame = wxFrame(nothing, KwxFFI.ID_ANY(), "Hello World - kwxJulia",
                    -1, -1, 400, 300, KwxFFI.DEFAULT_FRAME_STYLE())

    create_status_bar(frame, 1, 0, KwxFFI.ID_ANY())
    set_status_text!(frame, "Click the button!", 0)

    button = wxButton(frame, KwxFFI.ID_ANY(), "Say Hello", -1, -1, 120, 40, 0)

    wx_connect!(button, KwxFFI.EVT_BUTTON()) do event
        set_status_text!(frame, "Hello from Julia!", 0)
    end

    sizer = wxBoxSizer(KwxFFI.VERTICAL())
    add_window!(sizer, button, 0, KwxFFI.ALL() | KwxFFI.ALIGN_CENTER(), 5, C_NULL)
    set_sizer!(frame, sizer, true)

    set_top_window(frame)
    show(frame)
end
```

More examples are in the [`examples/`](examples/) directory.

## Type Hierarchy

Types mirror the wxWidgets C++ class hierarchy using Julia abstract types:

```
wxObject
├── wxEvtHandler
│   └── wxWindow
│       ├── wxControl (wxButton, wxStaticText, wxTextCtrl, wxCheckBox, wxComboBox, wxListBox)
│       └── wxTopLevelWindow (wxFrame)
└── wxSizer (wxBoxSizer, wxGridSizer, wxFlexGridSizer, wxGridBagSizer, wxWrapSizer)
```

This enables idiomatic multiple dispatch — e.g., `show` and `set_label!` work on any `wxWindow` subtype.

## Naming Conventions

Types use the `wx` lowercase prefix (matching C++ wxWidgets) rather than Julia's conventional `Wx` PascalCase. This makes it straightforward for wxWidgets developers to map between the Julia and C++ APIs.

| Entity             | Convention   | Example                                                |
| ------------------ | ------------ | ------------------------------------------------------ |
| Types              | `wx` prefix  | `wxFrame`, `wxButton`                                  |
| Constructors       | C++ argument order | `wxFrame(parent, id, text, x, y, w, h, style)`  |
| Methods            | `snake_case` | `set_status_text!(frame, "text", 0)`                   |
| Mutating functions | trailing `!` | `set_value!(ctrl, "text")`, `clear!(ctrl)`            |
| Constants / events | Via `KwxFFI` | `KwxFFI.ALL()`, `KwxFFI.ID_ANY()`, `KwxFFI.EVT_BUTTON()` |

## Requirements

- **Julia** 1.10 or later
- The **kwxJuliaFFI** shared library, either
  - built locally into `bin/Release/kwxJuliaFFI.dll` (takes precedence), or
  - installed automatically as a Julia artifact from `Artifacts.toml` when the package is added with `Pkg`.

### Installing the package

```julia
using Pkg
Pkg.add(url = "https://github.com/KeyWorksRW/kwxJulia")
```

`Pkg` installs the generated `wx/` bindings and downloads the matching
`kwxJuliaFFI` artifact for your platform (Windows x86_64 today). No compiler,
CMake, or wxWidgets download is needed on the user's machine.

### Building the native library from source

Building kwxJuliaFFI requires:

- A C/C++ toolchain with **C++23** support (MSVC or MSYS2 clang64 on Windows)
- **CMake** 4.2 (3.30 minimum)
- **Ninja** build system
- A sibling checkout of [KeyWorksRW/kwxFFI](https://github.com/KeyWorksRW/kwxFFI) at `../kwxFFI`

Configure and build (Windows defaults to the prebuilt kwxFFI + wxWidgets bundle):

```sh
cmake --preset ninja-clang
cmake --build build --config Release
```

A release build is placed in `bin/Release/kwxJuliaFFI.dll`. This path is checked
first at module init, so a local build works without a published artifact.

### Weekly artifact publishing

`.github/workflows/publish-artifacts.yml` runs every Monday (and on demand): it
builds the library from the current `kwxFFI` checkout, packs `kwxJuliaFFI.dll`
with its `libc++.dll` runtime dependency, and publishes it the same way kwxFFI
does its prebuilt bundle:

- `kwxjulia-win-clang-latest` — rolling **prerelease**, title/notes/asset replaced
  in place on every run;
- `kwxjulia-win-clang-<version>` — immutable plain git tag marking the source
  commit of that build.

It then rewrites `Artifacts.toml` (`git-tree-sha1` + asset `sha256`) and pushes
it to `main`. Because the rolling asset is replaced in place, `Artifacts.toml`
only ever matches the newest upload — a `Pkg` download that coincides with a
publish can fail integrity verification until the next fetch.

## License

Apache License 2.0 — see [LICENSE](LICENSE) for details.
