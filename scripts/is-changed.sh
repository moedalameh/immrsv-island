#!/bin/bash
# Says with its exit code whether this copy of the code has changes that the official Island does not: 0 is yes.
cd "$(dirname "$0")/.."
git rev-parse --git-dir >/dev/null 2>&1 || exit 1
case "$(git remote get-url origin 2>/dev/null)" in *moedalameh/immrsv-island|*moedalameh/immrsv-island.git) ;; *) exit 0 ;; esac
[ -z "$(git status --porcelain -- Sources Resources Package.swift 2>/dev/null)" ] || exit 0
! git merge-base --is-ancestor HEAD origin/main 2>/dev/null
