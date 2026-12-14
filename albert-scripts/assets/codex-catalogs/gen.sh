#!/bin/bash
# Generate mp.json (Codex model catalog for the magpie provider).
#   models.json            fields that differ per model; edit this file
#   template-default.json  shared fields for Claude / Gemini / DeepSeek ("t": "d")
#   template-gpt.json      shared fields for GPT ("t": "g")
# Do not edit mp.json by hand. Restart VSCode Codex after regenerating.
set -euo pipefail
cd "$(dirname "$0")"

jq -n --slurpfile l models.json \
  --slurpfile d template-default.json \
  --slurpfile g template-gpt.json '
  {
    none: "No reasoning",
    low: "Fast responses with lighter reasoning",
    medium: "Balances speed and reasoning depth for everyday tasks",
    high: "Greater reasoning depth for complex problems",
    xhigh: "Extra high reasoning depth for complex problems",
    max: "Maximum reasoning depth for the hardest problems",
    ultra: "Maximum reasoning with automatic task delegation"
  } as $desc
  | {models: [ $l[0] | to_entries[] | .key as $i | .value as $m
      | (if $m.t == "g" then $g[0] else $d[0] end)
      + { slug: $m.slug, display_name: $m.name,
          description: "magpie (\($m.slug))",
          default_reasoning_level: $m.def,
          supported_reasoning_levels: [$m.r[] | {effort: ., description: $desc[.]}],
          priority: $i, context_window: $m.ctx, max_context_window: $m.ctx } ] }' > mp.json.tmp
mv mp.json.tmp mp.json
