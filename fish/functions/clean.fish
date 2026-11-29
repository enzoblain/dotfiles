function clean --description "Clean build artifacts of your own projects and .DS_Store files"
    argparse h/help n/dry-run -- $argv
    or return 1

    if set -q _flag_help
        echo "Usage: clean [-n|--dry-run] [DIR...]"
        echo "Deletes the build/dependency folders of your own projects, detected by their manifest:"
        echo "  rust     target/ (Cargo.toml, via cargo clean)    noir     target/ (Nargo.toml)"
        echo "  npm      node_modules/ (package.json)              js       dist/ .next/ .svelte-kit/ .nuxt/ .turbo/"
        echo "                                                              .parcel-cache/ .vite/ build/ (package.json)"
        echo "  python   __pycache__/ .pytest_cache/ .mypy_cache/ .ruff_cache/, .venv/ venv/, dist/ (pyproject.toml)"
        echo "  haskell  dist-newstyle/ (*.cabal, cabal.project), .stack-work/ (stack.yaml)"
        echo "  ocaml    _build/ (dune-project)                    elixir   _build/ (mix.exs)"
        echo "  swift    .build/ (Package.swift)                   xcode    build/ (*.xcodeproj, project.yml), DerivedData"
        echo "  zig      .zig-cache/ zig-cache/ zig-out/ (build.zig)"
        echo "  c        build/ (CMakeLists.txt, meson.build)      java     target/ (pom.xml), build/ .gradle/ (Gradle)"
        echo "  julia    build/ (make.jl, Documenter docs)         foundry  out/ cache/ (foundry.toml)"
        echo "  go       build and test cache (via go clean -cache -testcache)"
        echo "A folder that contains files tracked by git is never deleted."
        echo "Also deletes .DS_Store files."
        echo "Skipped: ~/Library, ~/Applications, hidden folders of \$HOME (~/.julia, ~/.cargo, ~/.opam...), .git, .Trash."
        echo "Default directory: \$HOME"
        return 0
    end

    set -l roots $argv
    test (count $roots) -eq 0; and set roots $HOME

    set -l names target node_modules dist .next .svelte-kit .nuxt .turbo .parcel-cache .vite \
        __pycache__ .pytest_cache .mypy_cache .ruff_cache .venv venv \
        dist-newstyle .stack-work _build .build build .gradle \
        .zig-cache zig-cache zig-out out cache
    set -l name_expr
    for n in $names
        set -a name_expr -o -name $n
    end
    set -e name_expr[1]

    set -l kinds
    set -l artifacts
    set -l ds_stores
    for root in $roots
        set -l prune_expr -name .git -o -name .Trash -o -path "$HOME/Library" -o -path "$HOME/Applications"
        # Toolchain and app data (~/.julia, ~/.cargo, ~/.opam, ~/.stack...) are not your projects.
        string match -q -- "$HOME/.*" $root; or set -a prune_expr -o -path "$HOME/.*"

        for found in (find $root \
                \( $prune_expr \) -prune -o \
                -type d \( $name_expr \) -prune -print -o \
                -type f -name .DS_Store -print 2>/dev/null)
            if test (basename $found) = .DS_Store
                set -a ds_stores $found
                continue
            end

            set -l kind (__clean_kind $found)
            test -n "$kind"; or continue
            # Never delete a folder that holds files tracked by git (e.g. a source folder named build/).
            set -l tracked (git -C (dirname $found) ls-files -- (basename $found) 2>/dev/null | head -n 1)
            test -z "$tracked"; or continue

            set -a kinds $kind
            set -a artifacts $found
        end

        # Xcode keeps the builds of your apps outside the projects.
        if test $root = $HOME
            for dd in $HOME/Library/Developer/Xcode/DerivedData/*
                test -d $dd; or continue
                set -a kinds xcode
                set -a artifacts $dd
            end

            # Go keeps its build and test cache outside the projects too.
            if command -q go
                set -l gocache (go env GOCACHE)
                if test -d "$gocache"
                    set -a kinds go
                    set -a artifacts $gocache
                end
            end
        end
    end

    if test (count $artifacts) -eq 0 -a (count $ds_stores) -eq 0
        echo "Nothing to clean."
        return 0
    end

    set -l total_kb 0
    set -l i 0
    for artifact in $artifacts
        set i (math $i + 1)
        set -l kind $kinds[$i]
        set -l shown (string replace -- $HOME "~" $artifact)

        set -l before_kb (du -sk $artifact 2>/dev/null | cut -f1)
        test -n "$before_kb"; or set before_kb 0
        set -l size (__clean_human $before_kb)

        if set -q _flag_dry_run
            printf "%-9s %-10s %s\n" "[$kind]" $size $shown
            set total_kb (math $total_kb + $before_kb)
            continue
        end

        printf "🧹 %-9s %-10s %s\n" "[$kind]" $size $shown
        if test $kind = rust; and command -q cargo
            cargo clean --quiet --manifest-path (dirname $artifact)/Cargo.toml
        else if test $kind = go
            go clean -cache -testcache
        else
            rm -rf $artifact
        end
        or echo "   ⚠️  failed for $shown"

        set -l after_kb 0
        test -d $artifact; and set after_kb (du -sk $artifact 2>/dev/null | cut -f1)
        set total_kb (math $total_kb + $before_kb - $after_kb)
    end

    set -l ds_count (count $ds_stores)
    if test $ds_count -gt 0
        set -l ds_kb (du -sk $ds_stores 2>/dev/null | awk '{s += $1} END {print s + 0}')
        set -l size (__clean_human $ds_kb)
        if set -q _flag_dry_run
            printf "%-9s %-10s %s\n" "[ds]" $size "$ds_count .DS_Store file(s)"
            set total_kb (math $total_kb + $ds_kb)
        else
            printf "🧹 %-9s %-10s %s\n" "[ds]" $size "$ds_count .DS_Store file(s)"
            rm -f $ds_stores
            set -l left (count (for f in $ds_stores; test -e $f; and echo $f; end))
            test $left -gt 0; and echo "   ⚠️  $left .DS_Store file(s) could not be deleted"
            set total_kb (math $total_kb + $ds_kb)
        end
    end

    echo
    set -l total (__clean_human $total_kb)
    set -l summary (count $artifacts)" build folder(s)"
    test $ds_count -gt 0; and set summary "$summary and $ds_count .DS_Store file(s)"
    if set -q _flag_dry_run
        echo "$summary to clean, $total would be freed (dry-run, nothing deleted)."
    else
        echo "$summary cleaned, $total freed."
    end
end

# Prints the kind of a build folder from the manifest next to it, or nothing if it is not one.
function __clean_kind --argument-names path
    set -l dir (dirname $path)
    set -l gradle $dir/build.gradle* $dir/settings.gradle*

    switch (basename $path)
        case target
            if test -f $dir/Cargo.toml
                echo rust
            else if test -f $dir/Nargo.toml
                echo noir
            else if test -f $dir/pom.xml
                echo java
            end
        case node_modules
            test -f $dir/package.json; and echo npm
        case .next .svelte-kit .nuxt .turbo .parcel-cache .vite
            test -f $dir/package.json; and echo js
        case dist
            if test -f $dir/package.json
                echo js
            else if test -f $dir/pyproject.toml -o -f $dir/setup.py
                echo python
            end
        case __pycache__ .pytest_cache .mypy_cache .ruff_cache
            echo python
        case .venv venv
            test -f $path/pyvenv.cfg; and echo python
        case dist-newstyle
            set -l cabal $dir/*.cabal
            if count $cabal >/dev/null; or test -f $dir/cabal.project
                echo haskell
            end
        case .stack-work
            test -f $dir/stack.yaml; and echo haskell
        case _build
            if test -f $dir/dune-project
                echo ocaml
            else if test -f $dir/mix.exs
                echo elixir
            end
        case .build
            test -f $dir/Package.swift; and echo swift
        case build
            set -l xcode $dir/*.xcodeproj
            if count $xcode >/dev/null; or test -f $dir/project.yml
                echo xcode
            else if test -f $dir/CMakeLists.txt -o -f $dir/meson.build
                echo c
            else if count $gradle >/dev/null
                echo java
            else if test -f $dir/make.jl
                echo julia
            else if test -f $dir/package.json
                echo js
            end
        case .gradle
            count $gradle >/dev/null; and echo java
        case .zig-cache zig-cache zig-out
            test -f $dir/build.zig; and echo zig
        case out cache
            test -f $dir/foundry.toml; and echo foundry
    end
end

function __clean_human --argument-names kb
    if test $kb -ge 1048576
        printf "%.2f GB" (math $kb / 1048576)
    else if test $kb -ge 1024
        printf "%.1f MB" (math $kb / 1024)
    else
        printf "%d KB" $kb
    end
end
