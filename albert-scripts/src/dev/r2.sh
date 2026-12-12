#!/bin/bash

# 凭据来自 ~/.my-misc/misc/r2/r2.env（sops 密文），make link 后解密到 mirror：
#   R2_ACCOUNT_ID / R2_ACCESS_KEY_ID / R2_SECRET_ACCESS_KEY / R2_BUCKET（默认桶）
# 路径参数：普通 key 相对默认桶；s3://<bucket>/<key> 原样使用。

function _ab.r2.envfile {
  local env_file="${HOME}/.plain_ops/mirror/r2/r2.env"
  if [[ ! -f "${env_file}" ]]; then
    _ab.ui.red "error: ${env_file} not found. Run: sops ~/.my-misc/misc/r2/r2.env && make -C ~/.my-misc link"
    return 1
  fi
  printf '%s\n' "${env_file}"
}

function _ab.r2.aws {
  command -v aws &>/dev/null || { _ab.ui.red "error: 'aws' is not installed (brew install awscli)."; return 1; }
  local env_file
  env_file=$(_ab.r2.envfile) || return 1
  (
    source "${env_file}"
    unset AWS_PROFILE AWS_SESSION_TOKEN
    export AWS_ACCESS_KEY_ID="${R2_ACCESS_KEY_ID}"
    export AWS_SECRET_ACCESS_KEY="${R2_SECRET_ACCESS_KEY}"
    export AWS_ENDPOINT_URL="https://${R2_ACCOUNT_ID}.r2.cloudflarestorage.com"
    export AWS_DEFAULT_REGION=auto
    export AWS_REQUEST_CHECKSUM_CALCULATION=when_required
    export AWS_RESPONSE_CHECKSUM_VALIDATION=when_required
    export AWS_PAGER=""
    aws "$@"
  )
}

function _ab.r2.uri {
  local key="${1:-}"
  case "${key}" in
    s3://*) printf '%s\n' "${key}"; return 0 ;;
  esac
  local env_file bucket
  env_file=$(_ab.r2.envfile) || return 1
  bucket=$(source "${env_file}" && printf '%s' "${R2_BUCKET:-}")
  [[ -n "${bucket}" ]] || { _ab.ui.red "error: R2_BUCKET is empty; pass s3://<bucket>/<key>."; return 1; }
  printf 's3://%s/%s\n' "${bucket}" "${key#/}"
}

function _ab.r2.confirm {
  local assume_yes="$1"
  shift
  [[ "${assume_yes}" == "1" ]] && return 0
  _ab.r2.aws "$@" --dryrun || return 1
  _ab.ui.yn "run the above? (pass -y to skip this check)"
}

function _ab.r2.pick {
  command -v fzf &>/dev/null || { _ab.ui.red "error: 'fzf' is not installed or not in PATH."; return 1; }
  local root
  root=$(_ab.r2.uri "") || return 1
  _ab.r2.aws s3 ls "${root}" --recursive |
    sed -E 's/^[0-9-]+ +[0-9:]+ +[0-9]+ //' |
    fzf --query="${1:-}" --height=40% --reverse --prompt="r2> "
}

# @desc: 以 R2 凭据和 endpoint 透传执行任意 aws 命令
# @usage: ab.r2 s3 ls | ab.r2 s3api list-buckets
# @tags: cloudflare r2 s3 aws
function ab.r2 {
  _ab.r2.aws "$@"
}

# @desc: 列出 R2 对象（默认桶根目录；目录前缀需以 / 结尾）
# @usage: ab.r2.ls [prefix/|s3://bucket/prefix/]
# @tags: cloudflare r2 s3 list
function ab.r2.ls {
  local uri
  uri=$(_ab.r2.uri "${1:-}") || return 1
  _ab.r2.aws s3 ls "${uri}" --human-readable
}

# @desc: 上传文件或目录到 R2（key 缺省为文件名；以 / 结尾则作为前缀；目录先 dryrun 确认，-y 跳过）
# @usage: ab.r2.put [-y] <local> [key|prefix/]
# @tags: cloudflare r2 s3 upload
function ab.r2.put {
  local assume_yes=0
  [[ "${1:-}" == "-y" ]] && { assume_yes=1; shift; }
  local src="${1:-}" key="${2:-}"
  [[ -e "${src}" ]] || { _ab.ui.red "usage: ab.r2.put [-y] <local> [key|prefix/]"; return 1; }
  [[ -z "${key}" || "${key}" == */ ]] && key="${key}${src##*/}"

  local uri
  uri=$(_ab.r2.uri "${key}") || return 1
  if [[ -d "${src}" ]]; then
    _ab.r2.confirm "${assume_yes}" s3 cp "${src}" "${uri}" --recursive || return 1
    _ab.r2.aws s3 cp "${src}" "${uri}" --recursive
  else
    _ab.r2.aws s3 cp "${src}" "${uri}"
  fi
}

# @desc: 从 R2 下载对象（不给 key 时 fzf 选择）
# @usage: ab.r2.get [key] [dest]
# @tags: cloudflare r2 s3 download
function ab.r2.get {
  local key="${1:-}" dest="${2:-.}"
  [[ -z "${key}" ]] && { key=$(_ab.r2.pick) || return 1; }

  local uri
  uri=$(_ab.r2.uri "${key}") || return 1
  _ab.r2.aws s3 cp "${uri}" "${dest}"
}

# @desc: 删除 R2 对象，执行前确认（不给 key 时 fzf 选择）
# @usage: ab.r2.rm [key]
# @tags: cloudflare r2 s3 delete
function ab.r2.rm {
  local key="${1:-}"
  [[ -z "${key}" ]] && { key=$(_ab.r2.pick) || return 1; }

  local uri
  uri=$(_ab.r2.uri "${key}") || return 1
  _ab.ui.yn "delete ${uri}?" || return 1
  _ab.r2.aws s3 rm "${uri}"
}

# @desc: 生成 R2 对象的预签名临时链接（默认 3600 秒，最长 604800；不给 key 时 fzf 选择）
# @usage: ab.r2.url [key] [expires_seconds]
# @tags: cloudflare r2 s3 presign share link
function ab.r2.url {
  local key="${1:-}" expires="${2:-3600}"
  [[ -z "${key}" ]] && { key=$(_ab.r2.pick) || return 1; }

  local uri
  uri=$(_ab.r2.uri "${key}") || return 1
  _ab.r2.aws s3 presign "${uri}" --expires-in "${expires}"
}

# @desc: 把本地目录增量同步到 R2 前缀（先 dryrun 确认，-y 跳过；追加 --delete 等参数透传给 aws s3 sync）
# @usage: ab.r2.sync [-y] <local_dir> [prefix/] [aws sync flags...]
# @tags: cloudflare r2 s3 sync backup
function ab.r2.sync {
  local assume_yes=0
  [[ "${1:-}" == "-y" ]] && { assume_yes=1; shift; }
  local src="${1:-}" prefix="${2:-}"
  [[ -d "${src}" ]] || { _ab.ui.red "usage: ab.r2.sync [-y] <local_dir> [prefix/] [aws sync flags...]"; return 1; }
  shift $(( $# < 2 ? $# : 2 ))

  local uri
  uri=$(_ab.r2.uri "${prefix}") || return 1
  _ab.r2.confirm "${assume_yes}" s3 sync "${src}" "${uri}" "$@" || return 1
  _ab.r2.aws s3 sync "${src}" "${uri}" "$@"
}
