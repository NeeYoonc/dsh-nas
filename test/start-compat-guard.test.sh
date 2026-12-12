#!/usr/bin/env bash
# 配置兼容守卫回归（build/start.sh.example 里的 guard_profile_config）
# 背景：dsh 0.3.0 移除了 agent-loop.agents，旧 profile 残留该键会让必需插件校验失败，
#   整个启动中止（真机 2026-12-12 实测）。守卫负责启动前把白名单里的已移除配置项注释掉并备份。
# 本测试不依赖 node：用桩函数覆盖版本探测，只验证 awk 注释逻辑本身。
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/scripts/lib/common.sh"
SRC="$ROOT/build/start.sh.example"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
FAIL=0
# 只做「断言失败计数」的包装，断言输出统一走公共库的 ok()/miss()
bad() { miss "$1"; FAIL=1; }

TABLE=$(sed -n '/^GUARD_RULES=/,/^$/p' "$SRC" | head -1)
[ -n "$TABLE" ] && ok "找到规则表: $TABLE" || { bad "规则表缺失"; exit 1; }

sed -n '/^# ---------- 配置兼容守卫/,/^cmd_start() {/p' "$SRC" | sed '$d' > "$WORK/guard.sh"
. "$WORK/guard.sh"
DSH_HOME_DIR="$WORK/home"
PROFILE_DIR="$DSH_HOME_DIR/profiles/web"
mkdir -p "$PROFILE_DIR"
PATCH="$PROFILE_DIR/cordis.patch.yml"
# 桩：不调 node，直接给定版本
STUB_VER=""
dsh_runtime_version() { [ -n "$STUB_VER" ] && echo "$STUB_VER"; }

echo "(1) 高版本 + agent-loop.agents → 注释该行且只注释该行"
cat > "$PATCH" <<'YAML'
- id: agent-loop
  name: "@deepseek-ai/dsh-agent-loop"
  config:
    agents: []
    maxParallelToolCalls: 9999
- id: other
  config:
    agents: []
YAML
STUB_VER="0.3.0-alpha.1"; guard_profile_config > "$WORK/out1" 2>&1
grep -q '^    # \[dsh-compat\] agents: \[\]' "$PATCH" \
  && ok "已注释（保留缩进）" || { bad "未注释"; cat "$PATCH"; }
[ "$(grep -c '^    agents: \[\]' "$PATCH")" = "1" ] \
  && ok "只动 agent-loop 块，other 块未动" || bad "误伤其它块"
grep -q '^    maxParallelToolCalls: 9999' "$PATCH" && ok "同块其它键保留" || bad "同块其它键被破坏"
ls "$PATCH".bak-* >/dev/null 2>&1 && ok "已备份" || bad "未备份"
grep -q 'compat' "$WORK/out1" && ok "有可见输出" || bad "无输出"

echo "(2) 幂等：重复执行不再改动、不重复备份"
sum1=$(cksum "$PATCH"); n1=$(ls "$PATCH".bak-* | wc -l)
guard_profile_config >/dev/null 2>&1
sum2=$(cksum "$PATCH"); n2=$(ls "$PATCH".bak-* | wc -l)
[ "$sum1" = "$sum2" ] && ok "内容不变" || bad "内容被改"
[ "$n1" = "$n2" ] && ok "未重复备份" || bad "重复备份"

echo "(3) 低于门槛版本（0.2.2-rc.1）不处理"
cat > "$PATCH" <<'YAML'
- id: agent-loop
  config:
    agents: []
YAML
STUB_VER="0.2.2-rc.1"; guard_profile_config >/dev/null 2>&1
grep -q '^    agents: \[\]' "$PATCH" && ok "未改动" || bad "被误改"

echo "(4) 没有 agent-loop 块时不处理"
cat > "$PATCH" <<'YAML'
- id: dshmarket
  config:
    agents: []
YAML
STUB_VER="0.3.1"; guard_profile_config >/dev/null 2>&1
grep -q '^    agents: \[\]' "$PATCH" && ok "未改动" || bad "被误改"

echo "(5) 多行子块整块注释"
cat > "$PATCH" <<'YAML'
- id: "agent-loop"
  config:
    agents:
      - id: a1
    maxParallelToolCalls: 1
YAML
STUB_VER="0.3.0"; guard_profile_config >/dev/null 2>&1
grep -q '# \[dsh-compat\] agents:' "$PATCH" && grep -q '# \[dsh-compat\] - id: a1' "$PATCH" \
  && ok "子块整块注释" || { bad "子块未整块注释"; cat "$PATCH"; }
grep -q '^    maxParallelToolCalls: 1' "$PATCH" && ok "子块之外的键保留" || bad "子块之外被误伤"

echo "(6) 版本探测失败（无 package.json）时不处理"
STUB_VER=""; guard_profile_config >/dev/null 2>&1
grep -q '^    maxParallelToolCalls: 1' "$PATCH" && ok "无版本信息时零改动" || bad "无版本时被改"

echo
[ "$FAIL" = 0 ] && echo "全部通过" || echo "有失败项"
exit "$FAIL"
