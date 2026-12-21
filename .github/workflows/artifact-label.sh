#!/usr/bin/env bash
set -eu

if [[ $GITHUB_REF_TYPE == tag ]]; then
  label=${GITHUB_REF_NAME#v}
else
  branch=${GITHUB_HEAD_REF:-$GITHUB_REF_NAME}
  branch=$(printf '%s' "$branch" | LC_ALL=C tr -cs 'a-zA-Z0-9._-' '-' | cut -c1-64)
  label="$branch-${GITHUB_SHA:0:7}"
fi
echo "$label"
