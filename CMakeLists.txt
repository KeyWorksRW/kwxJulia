# CMake 3.30 required for FetchContent performance improvements (CMP0168)
cmake_minimum_required(VERSION 3.30)

string( TIMESTAMP YEAR "%y" ) # e.g., "25"
string( TIMESTAMP DOY "%j" ) # e.g., "192"
string( TIMESTAMP PROJECT_YEAR "%Y" )
math( EXPR BUILD_NUM "${YEAR}%100 * 1000 + ${DOY}" )

set( PROJECT_VERSION_MAJOR 0 )
set( PROJECT_VERSION_MINOR 1 )
set( PROJECT_VERSION_PATCH 0 )
set( PROJECT_VERSION_BUILD ${BUILD_NUM} )
set( PROJECT_VERSION_YEAR ${PROJECT_YEAR} )

project( kwxJuliaFFI
    LANGUAGES C CXX
    VERSION ${PROJECT_VERSION_MAJOR}.${PROJECT_VERSION_MINOR}.${PROJECT_VERSION_PATCH}.${PROJECT_VERSION_BUILD}
    DESCRIPTION "kwxJuliaFFI - Julia bindings for wxWidgets via kwxFFI"
    HOMEPAGE_URL "https://github.com/KeyWorksRW/kwxJulia" )

# ###################### General Settings #######################
set( CMAKE_CXX_STANDARD 23 )
set( CMAKE_CXX_STANDARD_REQUIRED True )
set( CMAKE_CXX_EXTENSIONS OFF )

# Only generate compile_commands.json for local development
if(NOT DEFINED ENV{CI})
    set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
endif()

# ###################### sccache #######################
find_program(SCCACHE_PROGRAM sccache)
if(SCCACHE_PROGRAM)
    message(STATUS "sccache found: ${SCCACHE_PROGRAM}")
    set(CMAKE_C_COMPILER_LAUNCHER "${SCCACHE_PROGRAM}")
    set(CMAKE_CXX_COMPILER_LAUNCHER "${SCCACHE_PROGRAM}")
else()
    message(STATUS "sccache not found; building without a compiler cache")
endif()

# ###################### Options #######################
# Force Release build (Julia FFI requires release runtime, not debug)
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "Build type" FORCE)
endif()
# For multi-config generators (Visual Studio, Ninja Multi-Config)
if(CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_CONFIGURATION_TYPES "Release" CACHE STRING "Available build types" FORCE)
endif()

# Use the published prebuilt kwxFFI + wxWidgets bundle instead of fetching and
# compiling them from source. Set to OFF to build from source, or to the path
# of an already-extracted bundle to skip the download. kwxFFI publishes no
# macOS/Linux bundle, so the non-Windows default stays OFF.
if(WIN32)
    option(KWXFFI_USE_PREBUILT "Use the prebuilt kwxFFI + wxWidgets bundle" ON)
else()
    option(KWXFFI_USE_PREBUILT "Use the prebuilt kwxFFI + wxWidgets bundle" OFF)
endif()

# Only generate compile_commands.json for local development
if ( NOT DEFINED ENV{CI} )
    # creates a compile_commands.json file in the build directory, suitable for clangd
    set( CMAKE_EXPORT_COMPILE_COMMANDS ON )
endif()

include( FetchContent )

# Suppress verbose FetchContent git output (CMake 3.30+)
set(FETCHCONTENT_QUIET ON)

#-----------------------------------------------------------------------------
# Download the prebuilt bundle for this toolchain lane when KWXFFI_USE_PREBUILT
# is the boolean ON (the default) rather than a path to an extracted bundle.
#-----------------------------------------------------------------------------
if(KWXFFI_USE_PREBUILT MATCHES "^([Oo][Nn]|[Tt][Rr][Uu][Ee]|[Yy][Ee][Ss]|1)$")
    if(MSVC OR CMAKE_CXX_SIMULATE_ID STREQUAL "MSVC")
        set(kwxffi_prebuilt_lane win-msvc)
    else()
        set(kwxffi_prebuilt_lane win-clang)
    endif()
    message(STATUS "Downloading prebuilt kwxFFI bundle (${kwxffi_prebuilt_lane}) ...")
    FetchContent_Declare(kwxffi_prebuilt
        URL https://github.com/KeyWorksRW/kwxFFI/releases/download/kwxffi-${kwxffi_prebuilt_lane}-latest/kwxffi-${kwxffi_prebuilt_lane}-Release.tar.xz
        DOWNLOAD_NO_PROGRESS TRUE
    )
    FetchContent_MakeAvailable(kwxffi_prebuilt)
    set(KWXFFI_USE_PREBUILT "${kwxffi_prebuilt_SOURCE_DIR}" CACHE PATH
        "Extracted prebuilt kwxFFI + wxWidgets tree" FORCE)
endif()

# Configure kwxFFI to build as a shared library (required for Julia @ccall)
set(KWXFFI_BUILD_SHARED ON CACHE BOOL "Build kwxFFI as a shared library" FORCE)

message( STATUS "Fetching kwxFFI and wxWidgets (this may take awhile) ..." )

FetchContent_Declare(
    kwxFFI
    # TEMPORARY: use the local sibling checkout so source changes show up immediately.
    # Restore the GIT_REPOSITORY line below to fetch from GitHub again.
    # GIT_REPOSITORY https://github.com/KeyWorksRW/kwxFFI.git
    SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../kwxFFI
    GIT_TAG origin/main
    GIT_SHALLOW TRUE
    UPDATE_DISCONNECTED FALSE  # Explicitly enable updates
)

message( NOTICE "Configuring kwxFFI..." )

FetchContent_MakeAvailable( kwxFFI )

if(NOT KWXFFI_USE_PREBUILT)
    # Override kwxFFI output directories to place DLLs in root bin/Release directory
    # Set per-config properties to prevent CMake from appending another /Release
    foreach(config IN ITEMS RELEASE DEBUG MINSIZEREL RELWITHDEBINFO)
        set_target_properties( kwxFFI PROPERTIES
            OUTPUT_NAME "kwxJuliaFFI"
            PREFIX ""
            ARCHIVE_OUTPUT_DIRECTORY_${config} "${CMAKE_BINARY_DIR}/import_libs"
            LIBRARY_OUTPUT_DIRECTORY_${config} "${PROJECT_SOURCE_DIR}/bin/Release"
            RUNTIME_OUTPUT_DIRECTORY_${config} "${PROJECT_SOURCE_DIR}/bin/Release"
        )
    endforeach()
else()
    # kwxFFI is an imported target from the prebuilt bundle, so the output
    # directory properties above are silent no-ops. Copy the DLL under the name
    # Julia loads (kwxJuliaFFI) into bin/Release instead.
    if(TARGET kwxFFI_shared)
        add_custom_target(kwxJuliaFFI_dll ALL
            COMMAND ${CMAKE_COMMAND} -E make_directory "${PROJECT_SOURCE_DIR}/bin/Release"
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                "$<TARGET_FILE:kwxFFI_shared>"
                "${PROJECT_SOURCE_DIR}/bin/Release/kwxJuliaFFI.dll"
            DEPENDS kwxFFI_shared
            VERBATIM
        )
    else()
        message(FATAL_ERROR
            "The prebuilt kwxFFI bundle does not provide the kwxFFI_shared target; "
            "kwxJulia needs the shared library as kwxJuliaFFI.dll.")
    endif()
endif()

message( NOTICE "kwxFFI has been fetched and configured." )
message( STATUS "kwxFFI sources: " ${kwxFFI_SOURCE_DIR} )

# ###################### kwxgen — Julia binding generator #######################

# add_subdirectory( ${kwxFFI_SOURCE_DIR}/kwxgen kwxgen-build )

# Every kwxFFI include participates in the parsed surface (kwx_classes.h pulls
# in the per-area headers), so glob them to keep the dependency list honest.
file( GLOB KWXFFI_HEADERS CONFIGURE_DEPENDS ${kwxFFI_SOURCE_DIR}/include/*.h )
set( KWXFFI_DEFS ${kwxFFI_SOURCE_DIR}/src/kwx_defs.cpp )

add_custom_command(
    OUTPUT  ${CMAKE_SOURCE_DIR}/wx/events_gen.jl
            ${CMAKE_SOURCE_DIR}/wx/keys_gen.jl
            ${CMAKE_SOURCE_DIR}/wx/constants_gen.jl
            ${CMAKE_SOURCE_DIR}/wx/classes_gen.jl
            ${CMAKE_SOURCE_DIR}/wx/freefuncs_gen.jl
            ${CMAKE_SOURCE_DIR}/wx/KwxFFI_gen.jl
            ${CMAKE_SOURCE_DIR}/wx/wx_app_gen.jl
            ${CMAKE_SOURCE_DIR}/wx/wx_events_gen.jl
    # kwxgen no longer falls back to the config file for the input paths, so the
    # headers/defs/output must be explicit. Run from the source root so the
    # remaining config-file settings stay resolvable.
    COMMAND kwxgen generate
                --headers ${kwxFFI_SOURCE_DIR}/include
                --defs    ${KWXFFI_DEFS}
                --lang    julia
                --out     ${CMAKE_SOURCE_DIR}/wx
                --libname kwxJuliaFFI
    # The app layer lives in the same wx/ tree.  Its target comes from
    # app_out_path in kwxgen.config.json (resolved relative to that file), so no
    # --out is passed here; `generate` never writes app output and `generate-app`
    # never writes the API tree.
    COMMAND kwxgen generate-app
                --headers ${kwxFFI_SOURCE_DIR}/include
                --defs    ${KWXFFI_DEFS}
                --lang    julia
    WORKING_DIRECTORY ${CMAKE_SOURCE_DIR}
    DEPENDS kwxgen ${KWXFFI_HEADERS} ${KWXFFI_DEFS}
            ${CMAKE_SOURCE_DIR}/kwxgen.config.json
    COMMENT "Generating Julia bindings via kwxgen (API tree and app layer)"
    VERBATIM
)

add_custom_target( generate_julia_bindings ALL
    DEPENDS
        ${CMAKE_SOURCE_DIR}/wx/events_gen.jl
        ${CMAKE_SOURCE_DIR}/wx/keys_gen.jl
        ${CMAKE_SOURCE_DIR}/wx/constants_gen.jl
        ${CMAKE_SOURCE_DIR}/wx/classes_gen.jl
        ${CMAKE_SOURCE_DIR}/wx/freefuncs_gen.jl
        ${CMAKE_SOURCE_DIR}/wx/KwxFFI_gen.jl
        ${CMAKE_SOURCE_DIR}/wx/wx_app_gen.jl
        ${CMAKE_SOURCE_DIR}/wx/wx_events_gen.jl
)

# Define wxWidgets paths (kwxFFI fetches wxWidgets as a subdependency)
if(KWXFFI_USE_PREBUILT)
    set( WX_SRC_DIR ${wxWidgets_SOURCE_DIR} )
    set( WX_BUILD_DIR ${wxWidgets_BUILD_DIR} )
else()
    # These match the FetchContent directory structure
    set( WX_SRC_DIR ${CMAKE_BINARY_DIR}/_deps/wxwidgets-src )
    set( WX_BUILD_DIR ${CMAKE_BINARY_DIR}/_deps/wxwidgets-build )
    if(WIN32)
        set( WX_LIB_DIR "${WX_BUILD_DIR}/lib/vc_x64_lib" )
    endif()
endif()
message( STATUS "wxWidgets sources: " ${WX_SRC_DIR} )
message( STATUS "wxWidgets build: " ${WX_BUILD_DIR} )
