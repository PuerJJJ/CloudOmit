#!/usr/bin/env bash

set -euo pipefail

script_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repository_root="$(cd "${script_directory}/.." && pwd)"
executable_path="${repository_root}/build/CloudOmitBenchmark"

required_sources=(
    "${repository_root}/Sources/Core/Rules.swift"
    "${repository_root}/Sources/Core/Scanner.swift"
    "${repository_root}/Benchmarks/Scan.swift"
)

for source_path in "${required_sources[@]}"; do
    if [[ ! -f "${source_path}" ]]; then
        printf 'Missing benchmark source: %s\n' "${source_path}" >&2
        exit 2
    fi
done

cd "${repository_root}"
mkdir -p build
swiftc -O -swift-version 5 "${required_sources[@]}" -o "${executable_path}"
exec "${executable_path}"
