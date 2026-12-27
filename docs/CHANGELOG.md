# 更新记录（CHANGELOG）

> 本文件承载**历史更新**。README 只保留"现在是什么样、怎么用"，不再逐条记录演变过程。
> 每条一行；同一日期内按"改动面"归类。**解释性内容见 `使用指南.md` / `构建与发布指南.md` / `打包规范.md` / `故障排查指南.md`。**

## 2026-12-27
- **0.4.0 构建卡死（`typescript7` 被裁剪）**：上游 0.4.0 把 CI 默认 TypeScript 编译器换成 `typescript7`（`package.json` 里 `typescript7: npm:typescript@7.1.2`；`scripts/typescript-compiler.ts` 在 `CI=true` 时默认 `typescript7`）。`prune-target.sh --before-install` 按白名单裁 devDeps，`typescript7` 不在 `extra` 里 → `pnpm install` 不装它 → `pnpm build` 报 `Error [ERR_MODULE_NOT_FOUND]: Cannot find package 'typescript7' imported from .../scripts/typescript-compiler.ts`。看门狗 12-26 起派发的 6 次构建（`#67`–`#72`）全挂在 `build-target`，同 main 提交失败 ≥3 次触发刹车 → 看起来「自动构建又停了」。修法：`build/build-prune-whitelist.json` 的 `extra` 加 `typescript7`（仅构建期使用，模式 B 出货裁剪本来就不含 extra，包体积不受影响）。同时修自动学习器日志 glob：实际构建日志在 `build/master-build/build/pnpm-build.log`，原 `build/master-build/*.log` 匹配不到 → 「学缺失依赖 → 入库 → 自动重建」闭环从 0.4.0 起失效（日志只扫到 `assets/pnpm-install.log`）。

## 2026-12-12
- **配置兼容守卫（启动前自动注释「新版已移除」的配置项）**：dsh `0.3.0-alpha.1` 移除了 `agent-loop.agents`（改为 `ctx.agents` API）。旧 profile 的 `cordis.patch.yml` 残留该键时，必需插件 `agent-loop` 校验失败 → `dsh: startup failed: 1 required plugin did not activate`，**整个实例起不来**（真机 2026-12-12 实测，只能手工删配置恢复）。`build/start.sh.example` 新增 `guard_profile_config()`：启动前读后端 dsh 版本（`node_modules/@deepseek-ai/dsh/package.json`），把 `GUARD_RULES` 白名单里「当前版本已移除」的配置项**整块注释**并备份 `<file>.bak-<时间戳>`；只动白名单条目、无改动零输出，版本探测失败或低于门槛一律不碰。首个规则 `0.3.0|agent-loop|agents`，以后加规则只需在表里加一行。版本比较用纯 awk（不依赖 `sort -V`，busybox/DSM 老 coreutils 也能跑）。回归测试 `test/start-compat-guard.test.sh`（注释/备份/幂等/低版本/无关块/多行子块/无版本信息，7 组场景）已接进 CI 守卫套件；并用 NAS 真实 `cordis.patch.yml` 回放验证：只注释 1 行、其余 200 行不动、处理后 YAML 仍可解析（15 个顶层条目）。
- **关闭打包体积门禁**（用户决定）：`defaults.size_limit_mb: 200 → 0`，`pack-fpk.sh` 的兜底默认值同步改为 0。起因是上游 `dsh-v0.3.0-alpha.1`（2026-12-11 发布）打出的 FPK 为 201MB、超过 200MB 阈值，`打 FPK（源码链路）` 步骤 `exit 1` → 整个 `pack-and-release` 作业失败 → 没有生成 Release（看门狗本身正常，`#102` 已在 12-12 03:34Z 派发了两条构建，`#48`/`#49` 均因该门禁失败）。体积趋势：`rc.5` 165.8MB → `0.2.3-alpha.1` 188.9MB → `alpha.3` 193.4MB → `alpha.4` 197.5MB → `0.3.0-alpha.1` 202MB，属上游功能增长，非打包失控。注意 SPK 侧本来就没有这道门禁（同版本 SPK 202MB 正常产出），FPK 是唯一被卡的平台。

- **看门狗静默停摆 3 天（根因：workflow YAML 块标量被 0 缩进的行截断）**：`195a6d7`（刹车按 main 提交计数）与 `bd6b88e`（对齐判定按 tag 精确查）两次改动里，内嵌的多行 python 有两行写成了 0 缩进。`run: |` 是块标量，遇到 0 缩进的行就**提前结束**，后面的行变成顶层散落文本 → GitHub 判定整个 `watch-official.yml` 无效。症状极具迷惑性：Actions 里生成的是 **0 个 job 的失败运行**（`#56`–`#58`），日志接口返回 404，工作流名字显示成文件路径，`schedule` 从此**不报错、不告警地再也不触发** → 上游 11-22 连发 `0.2.3-alpha.1`/`alpha.2`，本仓一直停在 `rc.5`。修法：两处 python 改成单行；`scripts/check-workflow-yaml.py` 的扫描范围从「只有 build.yml」扩到**全部 workflow**，并新增块标量提前结束检查（块标量后出现更浅缩进且不像 YAML 结构的行即报错）。

- **预览版（alpha/beta）纳入自动构建发布**（用户 2026-11-23 明确要求）：`scripts/fetch-dsh-latest.sh` 默认改为**所有 tag 都参与挑选**，不再跳过上游 `alpha`/`beta`；开发版 Release 仍标 `prerelease`（不占 GitHub `Latest`，套件源只读 `releases/latest` 故不受影响）。要回到「只追正式版」设 `DSH_FORMAL_ONLY=1`（原 `DSH_ALLOW_PRERELEASE=1` 的语义现在是默认值）。

- **预览版版本号带通道与序号**：`x.y.z-alpha.N` / `x.y.z-beta.N` 原来是退化成三段 `x.y.z`，导致同一主版本的 `alpha.1` 与 `alpha.2` 得到**完全相同**的套件版本号（套件中心不提示预览版之间的升级，两个包也无法区分）。改为 `alpha.N → x.y.z-1NN`、`beta.N → x.y.z-2NN`（序号补两位）；feature 段仍小于同主版本 rc（`0.2.3-103 < 0.2.3.1`），与已发布的 `alpha.1 = 0.2.3-101`、`alpha.2 = 0.2.3-102` 保持一致。仅影响预览版，正式版（rc）版本号一字节未变。

## 2026-11-20
- **rc.4 / rc.5 为何没出包（两条独立故障，均已修）**：
  1. `test/apply-wizard-ports.test.sh` 依赖调用方环境：installer 母版第 2 行 `PACKAGE_NAME="$SYNOPKG_PKGNAME"` 在开了 `set -u` 的测试里，遇到 CI / 干净 shell 没有该变量就以 unbound variable 中断 `source` → `apply_wizard_ports` 从未定义 → 三个场景全退化成打包默认值。该测试 11-15 才接进 CI，之后每个构建都红在「守卫套件」，看门狗「同版本连续失败 ≥3 次」刹车随即生效，Release 停更在 rc.3。修法：场景子 shell 里显式 `export SYNOPKG_PKGNAME` 并临时 `set +u` 包住 `source`。
  2. 构建期 `api.github.com` 走**匿名**配额（60 次/小时）；GitHub 托管机出口 IP 共享，容易被别的任务打满 → 随机报「✗ 无法从 api.github.com 读取 …/package.json」。修法：`fetch-dsh-latest.sh` 的所有调用点统一传 `DS_FETCH_TOKEN`（`build-target` 的 tag 解析、`setup-node-env` 的 engines 推导、`watch-official` 的 tag 判定），走认证配额 5000 次/小时。
- **看门狗「是否已对齐」改为按 tag 精确查**：原来用 `releases/latest` 代表「本仓已发布到哪版」，但补构建历史版本会打乱它 —— 事后补出来的 rc.4（`created_at` 比 rc.5 更晚）会被 GitHub 当成 latest，于是看门狗以为 rc.5 还没发过，每 30 分钟重建一次 rc.5。改为直接查 `releases/tags/<官方 tag>` 是否存在；`scripts/watch-official-local.sh` 的本机探活同步改口径。
- **看门狗刹车改为「按当前 main 提交计数」**：原来只数「该版本发布以来的失败次数」，于是失败全发生在旧提交上也照样永久刹住 —— 本地修好、推送后仍拒绝重试，只能手动 dispatch。现在只统计 `head_sha == main HEAD` 的失败：main 一前进（提交修复）计数归零自动再试，同一提交上失败 3 次才刹车；取不到 HEAD 时退回旧口径。

## 2026-11-15
- **向导端口回归测试修复并纳入 CI**：固定数据根（方案 C）后 `test/apply-wizard-ports.test.sh` 的断言仍指向旧路径 `<数据目录>/<版本>/ports`，导致 S2/S3 恒失败（S1 反而因历史夹具恰好躺在旧路径上「假通过」）；该测试此前未被 CI 引用，所以一直没人发现。断言改读 `<数据目录>/ports`，并在 `build.yml` 守卫套件中补跑它。
- 上游同步（只取与本仓设计不冲突的部分）：看门狗「实际触发频率受 GitHub `schedule` 降频影响」的实测说明（约 8 小时，官方发版到本仓出包可能延迟数小时）、`docs/可行性-OpenWrt与iStoreOS.md` 及其 Docker 路线结论。跳过上游「端口文件按版本取 / README 版本隔离」两个提交 —— 与本仓固定数据根设计冲突。

## 2026-11-06
- **数据布局改为固定数据根（方案 C）**：不再按 `<版本>` 分子目录，与桌面端一致只有一份 `<数据目录>/.dsh`（+ `.config` / `.local`）。升级 / 卸载重装 / 回滚都读写同一份数据 → 插件、凭据、用户 patch、全局 CLI（pnpm 全局包）、插件状态、会话天然保留。首次升级时 `start.sh` 自动把旧布局 `<数据目录>/<版本>/{.dsh,.config,.local}` 搬到根下，并在旧版本目录留软链（回滚仍可读）；`ports` 也改到数据根（兼容读旧布局）。卸载「彻底删除」清掉数据根下的用户数据与旧版本残留。
- 文档同步：`docs/使用指南.md` §7 说明迁移机制与「想从干净状态开始」的做法。

## 2026-11-05（自建仓 `dsh-nas`）
- 仓库改为自建私有副本 `NeeYoonc/dsh-nas`（非 fork），补 `LICENSE` + `NOTICE`，README 标注来源与通道口径。
- Release 通道口径：只发正式版（rc 及以上）；拉源码默认排除上游 alpha/beta（`DSH_ALLOW_PRERELEASE=1` 可放开）。
- 正式版按 `x86_64` + `arm64` 双架构构建，同一 Release 下 4 个产物（spk/fpk × 双架构）。
- 看门狗去掉「成功后暂停 6 小时」冷却 → 上游一发新版立刻追；新增「同一版本连续失败 ≥3 次」刹车（防无限重试烧额度）；派发时显式钉住 `dsh_tag`。
- 文档补充「账号登录仅回环地址可用」：README 新增专节，`docs/故障排查指南.md` 新增 §2.5（症状 → 判据 → 处置：`netsh` 端口转发 / SSH 隧道做一次性登录，或改用 API Key）。

## 2026-11-01
- README 重写为使用手册（1046 行 → 精简版），机制与排障内容全部移出。
- docs 重组为四份指南：`使用指南.md`、`构建与发布指南.md`、`打包规范.md`、`故障排查指南.md`（症状 → 判据 → 处置）。
- 吸收并删除 `docs/skills/` 四份与两份设计稿；删除 `docs/.trash/` 四份旧稿（均可从 git 历史恢复）。

## 2026-10-09（下半场：FPK 安装/启动/门户全链路打通）

**FPK 安装「设置目录权限失败」**
- 根因：npm/pnpm 软链打包后成自引用/损坏链接，fnOS 解压逐条目设 ACL 时 `acl_get_file failed`。
- 修法：app.tgz 后处理 —— 删全部软链、条目 uid/gid 归 root、目录 755 / 文件 644；软链清单存 `links.tar`，
  安装期由 `cmd/install_callback` 原样解回（逐行 ln -s 的文本清单会错 542 条，已弃用）。
- 验证：`appcenter-cli check` 由 Not Installed → **Installed**。

**FPK 装完启动不了 / 插件全挂**
- 根因一：`pack-fpk.sh` 钩子循环漏了 `install_callback`（fnOS 安装钩子不执行）。
- 根因二：`pack-fpk.sh` 从未调用 `build/fix-runtime-deps.sh`（SPK 一直有）→ 缺 `is-plain-obj`/`jsbi`
  等运行时传递依赖 → `plugin-manager`/`otel`/`schedule`/`office-to-pdf` failed to import、
  `tool-schedule never started`、新建会话失败。

**门户/套件打开打不开**
- `sync_portal_token` 只认 DSM 的 `/var/packages/…`，飞牛上不命中 → 补上飞牛路径。
- 反代的「自动带 token」分支排在 403 之后，而 fnOS 套件打开与地址栏直连**都发 `sec-fetch-site=none`**
  无法区分 → 从套件图标打开必吃 403。改为自动跳转前置、403 仅在拿不到 token 时兜底。
- 验证：模拟套件打开（不带 token）→ 302 带 token → 最终 **HTTP 200**。

**临时目录**
- `TMPDIR` 不再落在应用数据目录（`<PKG_VAR>/<version>/tmp`），改用平台自带的按应用临时目录
  （`$TRIM_PKGTMP` / `/var/apps/<app>/tmp` → `/vol2/@apptemp/<app>`；群晖用 `/var/packages/<app>/tmp`）。

**CI**
- 新增 `workflow_dispatch` 输入 `dsh_tag`，可指定官方 tag 构建（用于补全历史版本）。
- 新增两个守卫：`check-package-parity.py`（以安装成功版本为基准比对两个包的结构/软链/悬空目标）、
  `check-packaging-invariants.py`（12 项打包不变量，已登记进 CI）。
- 清理：删掉 pack-fpk.sh/README 里当初 AI 猜测的错误码与已被推翻的实验结论，只留可复现事实与做法。

## 2026-10-09

**CI / 自动化**
- 新增官方更新看门狗 `watch-official.yml`：每 30 分钟比对官方最新 tag ↔ 本仓最新 Release tag；未对齐、且无构建在跑、且距上次成功构建 ≥6 小时 → 自动触发构建。判定无状态。
- 取消每日 04:00 UTC 定时构建：它与看门狗的"成功后暂停 6 小时"口径冲突（cron 是无条件构建）。
- 新增**失败自愈（方案 B）**：`build-target` 失败时从真实失败日志反查缺失依赖（含 `Could not find a declaration file for module 'X'` → `@types/X` 映射），学进裁剪白名单后 commit + push 入库，并自动重建一次；白名单无变化则不提交（无死循环）。
- 修复方案 B 两个缺陷（#84 真机暴露）：`changed` 输出必须写在 `push` **之前**；重建步条件必须用 `always()` 而非 `failure()`。

**依赖安装**
- `build-common.sh` 装依赖前**并发探测** npm 候选源，取【HTTP 2xx/3xx 且耗时最短】者（`NPM_REGISTRY_CANDIDATES`，加镜像只加一行）。
- 参数类错误（`Unknown option` / `ERR_PNPM_BAD_OPTION` / `ERR_PNPM_INVALID`）不再重试（原先白等 3×30 秒）。
- 修复 `_pnpm_install` 传空参数导致的 `Unknown option: 'frozen-lockfile'` 误报。

**源码获取**
- `fetch-dsh-latest.sh` 固化快通道 `DSH_GIT_MIRROR_PREFIX`（与 dsh-git-push 插件 `lib/git/endpoints.js` 同一口径；默认关，`api.github.com` 不走镜像）。

**裁剪白名单**
- 自动学习补入 `papaparse`、`@types/papaparse`（官方 alpha.2 新增 `scripts/primary-runtime/prune-python-tests.ts` 引入）。

**网页安装工具（路径 A 前端改造）**
- 建立设计令牌层（`:root`），行内 `style=` 72 处 → 0 处。
- 按 WCAG 修正全部不达标配色（23 组配对逐一验算，最低 4.71:1）。
- 补响应式（原 0 个 `@media`）；启用暗色（跟随系统 + 顶栏手动切换，首帧无闪烁）。
- `innerHTML` 6 处 → 0 处（改 DOM API 构造），行内 `onclick` → `addEventListener`。
- 修复 `install.html` 跨行字符串导致**整页 JS 失效**的 P0。
- 新增守卫 `check-html-inline-js.py`（用 `node --check` 真解析内联 JS）。

**文档**
- README 精简为"现状 + 用法"；历史更新移入本文件；解释性内容移入 `docs/` 指南。
- 删除 README「已知待办」节（CSP 一项的说明改由 `install.html` 的豁免注释承载）。

## 2026-10-08
- 网页安装工具新增「构建参数」面板 + `/api/build-config`：品牌/简介/端口可按次覆盖，版本号同步官方不可自定义。
- SPK 入参命名空间统一为 `SPKCFG_*`（与 FPK 的 `FPKCFG_*` 对称），并让环境覆盖真正生效（YAML 不再无条件覆盖）。
- 新增 `config/` 目录：只存可入库模板（`*.default.json`），脚本实读位置不变。

## 2026-10-07
- 门户入口 URL 无条件携带 token（方案 A）：`gen-portal --token` + 运行期 `sync_portal_token()`。
- 新增 `scripts/prune-release-assets.py`：发布后清理改名残留的旧产物资产（默认启用，`vars.PRUNE_OLD_ASSETS=false` 关闭）。
- 删除 `build/build-excludes.json` 中已废弃的 `slim` 段。
- SPK 产物文件名改用完整版本（与 FPK 统一）。

## 2026-10-06
- 记录反代媒体请求内部直通方案（后并入 `docs/故障排查指南.md` §3.2）。

## 2026-10-05
- `start.sh` 支持 `gen-portal --token`；门户配置与 token 轮换对齐。

## 2026-10-04
- CI 重构为 2 个 job（`build-target` / `pack-and-release`），构建只做一次。
- 新增「保留数据」勾选框：卸载/修复默认保留 `@appdata`/`@apphome`/`@appshare`。
- 新增守卫：`check-workflow-yaml.py` / `check-build-naming.py` / `check-common-functions.py`。
- FPK 两条链路（源码 + npm）一律都构建，取消 `FPK_MODE` 开关。

## 2026-10-03
- 新增网络容错：`npm_config_fetch_timeout=600s` + `retries=5` + 失败重试 3 次 + `npmmirror` 兜底。
- `build-config.yaml` 成为端口与品牌元数据权威源；脚本内禁止写死端口。
- 新增 `learn-prune-whitelist.sh`（白名单自动学习，含 TS7016 → `@types/X` 映射）。

## 2026-10-02
- `fetch-dsh-latest.sh` 不再自找凭据文件（token 只接受显式传入）。

## 2026-09-15
- `install-config.json` 归位 `web-install/`（与脚本同目录，单一来源）。

## 2026-09-14
- 新增 install 前白名单裁剪（`prune-target.sh --before-install`），修复 CI 磁盘爆盘。
- `--no-frozen-lockfile`：裁剪 devDeps 后 lockfile 不一致，CI 默认 frozen 会拒绝安装。

## 2026-09-13
- 新增 `gen-prune-whitelist.sh`（从 npm 链路 `package-lock.json` 生成 `lockfileDeps`）。
- 新增 SPK/FPK 打包验收清单（历史文档）。

## 2026-09-12
- `native/` 排除策略定案：`node-addon-system-linux-x64` 软链真身必须保留。
- `build-config.yaml` 迁移至 `build/`。

## 2026-09-11
- 确立配置文件职责分离（`install-config.json` 连接配置 / `build-config.yaml` 打包权威）。
