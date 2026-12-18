# Helpers for publishing the kwxJuliaFFI native artifact.
#
#   julia artifacts.jl pack <src_dir> <tarball> <github_output>
#   julia artifacts.jl bind <artifacts_toml> <url> <tree_sha1> <sha256> <os> <arch>
#
# `pack` turns <src_dir> into an artifact (hashed the way Julia's Pkg expects),
# archives it to <tarball>, and appends the hashes to a GitHub Actions output
# file.  `bind` writes (or replaces) the platform entry for the artifact named
# `kwxJuliaFFI` in an Artifacts.toml.  Both are used by publish-artifacts.yml and
# work identically when run locally.

using Base.BinaryPlatforms
using Pkg.Artifacts
using SHA

const ARTIFACT_NAME = "kwxJuliaFFI"

function pack(src_dir::AbstractString, tarball::AbstractString, github_output::AbstractString)
    isdir(src_dir) || error("artifact source directory does not exist: $src_dir")
    isempty(readdir(src_dir)) && error("artifact source directory is empty: $src_dir")

    tree_hash = create_artifact() do dir
        for f in sort(readdir(src_dir; join = true))
            isfile(f) || error("only files are expected in the artifact directory, found: $f")
            cp(f, joinpath(dir, basename(f)))
        end
    end

    sha256 = archive_artifact(tree_hash, tarball)

    tree = bytes2hex(tree_hash.bytes)
    size = filesize(tarball)
    println("artifact tree-sha1: $tree")
    println("artifact tarball:   $tarball")
    println("artifact sha256:    $sha256")
    println("artifact size:      $size")

    if !isempty(github_output)
        open(github_output, "a") do io
            println(io, "tree_sha1=$tree")
            println(io, "sha256=$sha256")
            println(io, "size=$size")
        end
    end
    return nothing
end

function bind(
    artifacts_toml::AbstractString,
    url::AbstractString,
    tree::AbstractString,
    sha256::AbstractString,
    os::AbstractString,
    arch::AbstractString,
)
    length(tree) == 40 || error("git-tree-sha1 must be 40 hex chars: $tree")
    length(sha256) == 64 || error("sha256 must be 64 hex chars: $sha256")

    # bind_artifact! creates the file when missing and replaces the entry for
    # this platform when it already exists (`force = true`).
    bind_artifact!(
        artifacts_toml,
        ARTIFACT_NAME,
        Base.SHA1(tree);
        platform = Platform(arch, os),
        download_info = [ArtifactDownloadInfo(url, sha256)],
        lazy = false,
        force = true,
    )
    println(read(artifacts_toml, String))
    return nothing
end

function main(args)
    if length(args) < 2
        error("usage: artifacts.jl pack <src_dir> <tarball> <github_output> | " *
              "bind <artifacts_toml> <url> <tree_sha1> <sha256> <os> <arch>")
    end
    cmd = args[1]
    if cmd == "pack"
        length(args) == 4 || error("usage: artifacts.jl pack <src_dir> <tarball> <github_output>")
        pack(args[2], args[3], args[4])
    elseif cmd == "bind"
        length(args) == 7 || error(
            "usage: artifacts.jl bind <artifacts_toml> <url> <tree_sha1> <sha256> <os> <arch>")
        bind(args[2], args[3], args[4], args[5], args[6], args[7])
    else
        error("unknown command: $cmd")
    end
    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    main(ARGS)
end
