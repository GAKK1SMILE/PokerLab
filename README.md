# PokerLab

在 Mac 上离线学习六人桌无限注德州扑克。所有金额以 BB 表示，仅作本地训练。应用使用 SwiftUI 和 SwiftData，启动与计算均不依赖网络、账号、浏览器或服务进程。

首次使用时，在项目根目录运行 [`./scripts/install.sh`](scripts/install.sh)，然后在启动台搜索 **PokerLab**。安装位置为 `~/Applications/PokerLab.app`。仓库保存源码，应用包和压缩包可按下方「构建与复验」的步骤在本机生成。

![图录首页](docs/images/home.png)

## 从第一关开始

1. 打开「图录」，点「扑克数学」。[当前专题](docs/images/chapter.png)直接列出八关，每一行都有图解和具体任务。可以从 A101 开始，也可以直接选感兴趣的一关。
2. 进入 [A101 摊牌到底谁赢](docs/images/lesson.png)，先看图解。遇到不熟的词，点「本关概念」查看定义、动画和牌例。关闭后仍在原处。点「开始练习」进入作答。
3. 看完[本题解析](docs/images/feedback.png)，按回车或点「下一关 A102」继续，想巩固同一技能就点「再练本关」。A108 的下一关是 A201，A308 接 B101，F208 结束后回到图录。
4. 图录会显示[接着学的位置](docs/images/home-progress.png)。未提交的草稿可以继续。已练关数按不同关卡统计，浏览讲解、跳过和同关重复作答不会多计。挑战星级和掌握度在复盘里单独查看。

[查看完整学习过程](docs/images/course.gif) · [练过一关后的专题页](docs/images/practiced.png)

## 随机训练

1. 进入「随机训练 → 随机发牌」。切到「转牌」，查看每一张可能河牌的出现概率和条件权益。点选一张会建立新的决策点，撤回可回到上一步。
2. 试试「只换金额」。手牌、对手组合和抽样不变，保本权益与跟注收益随价格变化。
3. 展开「计算过程与假设」。四行公式的变量和等号各自左对齐。悬停显示本手代入值和分项，点按可固定。选择「全部代入」可同时对照四项。
4. 切换「先答后看」，估计权益并选择跟注或弃牌。展示的一次模拟摊牌不会重判原选择。用「牌局 → 复制牌局码」可保留当前完整状态。
5. 输入 ⌘K 搜索 A103 或「补牌」，即可从随机训练转到对应关卡。[查看随机训练桌](docs/images/lab.png)。

[公式交互预览](docs/images/formula.gif)　·　[图录悬停预览](docs/images/gallery-motion.gif)　·　[发牌预览](docs/images/deal-motion.gif)

## 作答与提交

[填写示例](docs/images/submit-flow.gif)演示了从漏选到提交的一整手。底栏显示当前缺几项、第一项名称与处理方法。点击缺项提示、点击提交或按回车，会定位到未完成的输入并保留已有答案。完成填写后再提交，判断对错只发生在评分时。

- A101 要从两张底牌和五张公共牌中选择五张。点左侧牌面或右侧小牌都能选择，再点取消。选择「仅用公共牌」会用当前五张公牌替换选择。若出现迁移题，还要回答对照后的问题。[漏填提示](docs/images/submit-locate.png) · [满五张后的界面](docs/images/submit-ready.png)
- 自由练习里的判断依据和信心是选填项。五题挑战和旧档案中的综合练习要选判断依据。逐街题先用 → 或「下一步」看到决策点。
- 允许留空的多选、选牌和范围题会明确标注，未选时按空集提交。排序需按顺序选完所有选项。滑块可直接输入数字，也可点两端填写边界值。分配权重时，首次设置一项后其余自动填 0，可逐项修改。
- 百分数输入 25 或 25% 均表示 25%，支持全角数字和与题面相符的单位。随机训练「先答后看」中的估计权益可留空。修改底池或下注额后先应用金额，再选行动。
- 暂停后从「继续练习」返回。未提交的输入不会记作错误答案。原有历史记录继续按各自的题目快照展示。

## 起手牌矩阵

在「随机训练 → 起手牌矩阵 → 查看组合」中，先看随机抽到的两张牌。把指针移到任意格，右侧的牌面、手牌名称、组合数和占比同时更新。移出矩阵回到原抽牌，原来的花色也会保留。

- 点按格子将它固定。点其他格直接换牌，点右侧的具体组合可指定花色。[窄窗口示例](docs/images/matrix-narrow.png)展示了 AKo 的 12 种花色。
- 再点当前格可继续悬停预览。按 Esc 或「解除固定」回到原抽牌。「重新抽牌」开始新的一手。
- 「描画范围」仍可多选。「教学表」仅允许点选有数据的格子。

[查看从 43s 切到 T3s 的过程](docs/images/matrix-inspection.gif)　·　[固定后的界面](docs/images/matrix-fixed.png)

## 看一手动画

[关卡列表](docs/images/levels.png)和[本关概念](docs/images/terms.png)中的小图会随指针展开。宽窗口中，停在关卡行还会看到[放大预览](docs/images/level-preview.png)。打开详情页，图解自动演示一遍。按 P 暂停或继续，按 ← / → 逐步看，或直接点下方进度条。开启系统「减少动态效果」或关闭 App 动效后，可以[手动翻步](docs/images/manual-lesson.png)。[缩略图和预览对照](docs/images/diagram-edges.png)展示了静止、展开途中和完全展开的效果。

![补牌去重、挤压加注、置信区间和边池分配](docs/images/lesson-motion.gif)

| 搜索编号 | 可以观察的变化 |
|---|---|
| [A103 组合听牌](docs/images/lesson-outs.png) | 8 张补顺牌与 9 张补花牌中有两张重复，合并成 15 张 |
| [K024 跟注保本权益](docs/images/concept-price.png) | 40 BB 原池加入双方各 20 BB，跟后 80 BB，保本权益 25% |
| [B303 大盲挤压](docs/images/narrow-detail.png) | CO 开池，按钮跟入，大盲随后加到 12 BB |
| K115 牌力被公共牌抵消 | 98 的两对在转牌公对后被 JJ 反超 |
| K187 威尔逊区间 | 保持 80% 的样本比例，比较 5、25 和 50 次观察的区间 |
| F107 主池、边池与退回 | 30、60、100 BB 分层，形成 90 BB 主池和 60 BB 边池，退还 40 BB |

同一主题的关卡和概念可以共用示例。图解使用独立的教学局面，随机练习以实际题面为准。挑战中主动查阅关联概念会依原规则记录提示。

## 训练模式

- **6 区、18 专题、144 关**。每关有分步动画、常见误判、现场例题与分步推导。支持自由练习、控制变量对照、五题挑战及自选混练。部分决策关另有「只选动作」。
- **288 张中英概念卡**。每张都有图解。可以搜索术语、缩写、编号和手牌。试试 3bet、MDF、GTO、JTs 或 As Kh。从搜索打开概念可进入其所属关卡。在关卡或练习内打开，关闭后原地继续。
- **本关挑战**。每轮 5 道题，后两项是迁移题。改变条件后需要重新判断，查看提示后会另补新题。
- **连续十手**。每手只问一个决策，覆盖六个训练区。可以标记或提前结束。统一复盘时标记、高信心错误优先，仅在同模型下比较可核算的收益损失。
- **复盘与进度**。顶部「复盘」集中显示[复盘记录](docs/images/history.png)、[学习进度](docs/images/progress.png)和个人牌谱。活跃会话可从右上「继续练习」找回。每轮挑战独立算星，掌握度另看最近十个不同场景、无提示且填写依据的首答。
- **个人牌谱**。从 F207 的「更多练习方式」或「复盘 → 个人牌谱」进入，可按决策点或按六人桌行动顺序录入。用 As Kh 这种格式记录牌张。未知牌留空，未知下注可以保留为问号。结构化录入会检查顺序、加注额、后手和是否重开加注权，遇到无法确定的动作会停在相应步骤。自由文字笔记原样保留。
- **攻防模型和矩阵**。可以比较均衡、固定偏差、对手反制和历史观察，也可描画并复原 13×13 范围。内置教学表为人工分档的练习材料。导入自己的表时请使用有权使用的数据。[格式与样例](docs/authoring.md)

## 快捷键

| 按键 | 用途 |
|---|---|
| ⌘1 / ⌘2 / ⌘3 | 分别进入图录、随机训练、复盘 |
| ⌘K | 全局搜索，含计算过程、错题和设置等快捷入口 |
| ⌘, | 打开设置与本地数据 |
| Esc | 在矩阵中解除固定，其他页面关闭侧页或返回 |
| N | 随机发牌页换整局 |
| 空格 | 在分析页、关卡或复盘页展开计算或解析 |
| M | 标记当前牌局、练习或收藏条目 |
| ← / → | 逐街题中回放和前进，关卡及概念详情页中查看上一步和下一步图解 |
| P | 在关卡及概念详情页暂停、播放或重播图解 |
| 1–9 | 选择第一组行动或小牌区中对应的牌，A101 使用 1–7 |
| Return | 回放前进、定位未填项或提交作答。单关练习看完解析后前往下一关，混练则进入下一手 |

[作答页](docs/images/practice.png)的底栏固定显示回放、信心和提交操作。窗口较窄时可点「去作答」跳转到输入区。[整轮复盘](docs/images/report.png)保留原题号。文本编辑时由输入框处理按键。「设置与本地数据」支持浅色、深色、跟随系统、字号、图录密度和动效。系统开启减少动态效果时，应用会停用自定义动效。

## 计算口径

随机训练按 52 张实体牌无放回发牌。未知对手默认使用全部相容组合，指定范围时先排除冲突，再按合法权重归一。只换河牌会先恢复被旧河牌挡住的候选。分析器只接收已知牌张。

| 单挑场景 | 计算 |
|---|---|
| 翻前，对手未知或有多个范围候选 | 固定 1,280,000 次独立模拟，附种子、约 95% 抽样区间与 EV 误差 |
| 翻前，双方明牌 | 精确枚举 1,712,304 种公共牌 |
| 翻牌，对手任意两张 | 精确枚举 1,070,190 种对局 |
| 转牌，对手任意两张 | 精确枚举 45,540 种对局 |
| 河牌，对手任意两张 | 精确比较 990 手对手底牌 |

模拟次数按用户的最新要求从原始设计中的 160,000 上调。原始设计文件与网页样板保持原状。旧牌局码恢复其原有抽样次数，便于重现历史。早街的随机分析采用跟后无新投入的终局假设。牌面与价格本身不决定对方策略。没有完整行动收益时不计算所谓的求解器分数或 EV 损失。

## 构建与复验

已使用 macOS 15.6.1、Apple Swift 6.2 和独立 Command Line Tools 构建。建议采用相同版本的工具链，或使用带对应 SDK 的完整 Xcode。Swift Package 的最低平台为 macOS 14。无需付费开发者账号，无第三方 Swift 依赖。

```sh
./scripts/run.sh
```

此命令相对脚本位置定位工程，构建发布版、组装资源、检查签名并启动应用。未安装时启动项目内的应用包，已安装时优先打开用户目录中的正式版。

- 首次安装到启动台执行 `./scripts/install.sh`。应用使用本机临时签名。
- 后续执行 `./scripts/build.sh` 或 `./scripts/run.sh` 会识别本项目的安装标记，在签名检查通过后原子交换应用内的 Contents。外层目录、应用标识和启动台入口不变。已打开的旧进程可用 ⌘Q 退出，重新打开即加载新版本。
- [`./scripts/build.sh --package-only`](scripts/build.sh) 只生成 `dist/PokerLab.app`。单独执行 `swift build` 或在 Xcode 按 ⌘R 不会同步到启动台。构建后运行 [`./scripts/archive.sh`](scripts/archive.sh) 可生成 `dist/PokerLab-arm64.zip`，脚本会解压并验证签名和内容一致性。
- 学习记录和设置与应用包分开。安装和更新脚本不读取个人练习、牌谱或备份。

也可以打开 [PokerLab.xcodeproj](PokerLab.xcodeproj)，选择共享的 PokerLab Scheme 和 My Mac，然后按 ⌘R。这个工程链接根目录的本地 Swift Package。完整 Xcode 可按以下方式检查。

```sh
xcodebuild -project PokerLab.xcodeproj -scheme PokerLab -configuration Release -derivedDataPath .build/Xcode build
```

### 更新后自动同步

这台 Mac 的 PokerLab 工作区已启用自动同步。正常更新用 `./scripts/build.sh`，更新后还要启动就用 `./scripts/run.sh`。首次安装的 `./scripts/install.sh` 也走同一流程。直接打开启动台的 App、在 Xcode 运行、只跑测试或执行 `./scripts/build.sh --package-only` 均不会发布代码。

1. [更新脚本](scripts/update.py)记录待测文件，运行发布版测试、内容检查和文档检查。测试不改写覆盖报告。通过后才组装、验签并更新已安装的程序。测试期间项目内容发生变化会中止本次更新。
2. 更新已有安装时只交换签名包里的 Contents。脚本会再次核对安装目录标识和文件。测试、打包或安装失败都不会推送。
3. 仅为实际变动创建本地提交。同步范围包括项目源码、测试、课程、指定资源、文档、脚本及工程配置。个人档案、凭据文件、临时目录、应用包和压缩包不纳入自动提交。脚本另有常见密钥格式检查。
4. 通过 GitHub CLI 确认账号、仓库编号、私有状态和推送权限，再快进更新 [GAKK1SMILE/PokerLab](https://github.com/GAKK1SMILE/PokerLab) 的 main 分支，最后核对远端提交。无内容变化时不产生空提交。

断网或推送失败时，已测试的本地版本仍可运行。退出码 3 表示本地更新已完成、同步尚未确认。恢复连接后再次运行构建脚本会一并补推待同步提交。其他分支、手动暂存的改动、未经核验的目标和远端分叉都会暂停同步。先检查提示和 `git status`，处理后重试。脚本不会强推或自动合并。

开关保存在仓库级 Git 配置中。新克隆默认关闭，需要启用时先确认 origin 为目标仓库的 HTTPS 地址，且 `gh` 已登录对应账号。可用 `git config --local pokerlab.autoSync true` 启用，或用 `git config --local pokerlab.autoSync false` 关闭。没有后台定时任务。

### 测试

```sh
./scripts/test.sh
python3 scripts/test-sync.py
./scripts/stress.sh 1000
POKERLAB_GALLERY_CHECK=1 POKERLAB_MOTION_CHECK=1 POKERLAB_LAYOUT_CHECK=1 POKERLAB_LESSON_CHECK=1 ./scripts/check-ui.sh
./scripts/benchmark.sh
POKERLAB_UI_BENCHMARK=1 ./scripts/check-ui.sh
POKERLAB_MATRIX_CHECK=1 ./scripts/check-ui.sh
POKERLAB_SUBMISSION_CHECK=1 ./scripts/check-ui.sh
POKERLAB_EDGE_CHECK=1 ./scripts/check-ui.sh
POKERLAB_COURSE_CHECK=1 ./scripts/check-ui.sh
```

- `./scripts/test.sh` 调用 Swift Testing、原型回归（检测到 Node 时）、全关内容检查与工程清单检查。完整 Xcode 可直接执行 `swift test -c release`。只有独立命令行工具时请使用 `./scripts/swift-tests.sh -c release`，它补上 Swift Testing 框架搜索路径。
- `python3 scripts/test-sync.py` 使用隔离的临时 Git 仓库、模拟安装和 GitHub 接口核验同步与故障恢复，不触及实际应用或远端。
- `./scripts/stress.sh 1000` 为每关运行 1,000 个固定种子及其变式，四组结果保存在 `.build/stress/group-*.log`。翻前全下题也按 128 万次模拟，压力测试用时较长。
- `./scripts/check-ui.sh` 在独立内存库中渲染原生窗口，检查不同尺寸、字号、主题、公式切换和旧任务取消。预览在 `.build/inspection`。需要已登录的 Mac 图形桌面。`./scripts/qa-window.sh` 可打开一个供手工交互测试的独立窗口。
- `./scripts/benchmark.sh` 用发布版测量权益计算、目录查询、图解数据准备与内存库读写。可单独传入 `engine`、`library` 或 `history`。`POKERLAB_UI_BENCHMARK=1` 可另测原生界面绘制。详见[性能对照](docs/performance.md)。
- `POKERLAB_MATRIX_CHECK=1` 检查 13×13 格子的指针位置和固定状态。`POKERLAB_EDGE_CHECK=1` 检查缩略图、侧栏、详情与图录的旋转外框和像素余量。两个选项分别运行。
- `POKERLAB_SUBMISSION_CHECK=1` 在独立内存库中复现 A101 原题，并检查漏答定位、错误答案、重复提交、挑战依据、窄窗口和随机训练。交互测试用的 PokerLab QA 不写入正式档案。
- `POKERLAB_COURSE_CHECK=1` 验证图录、专题、概念弹窗、草稿恢复、下一关、跨专题与跨区、最后一关、返回搜索结果和浏览计数。
- [逐关覆盖记录](docs/coverage.md) 由 ContentCheck 生成。[查看本机验证记录](docs/verification.md)。[教学内容维护](docs/authoring.md) 包含复用已有题型的最小样例。

### 本地数据与恢复

数据目录为 `~/Library/Application Support/PokerLab/`。SwiftData 使用 PokerLab.store 和系统维护的配套文件。个人牌谱独立保存，不加入公共题目生成器。

在「设置与本地数据」导出带版本号的 JSON。恢复前会检查结构、题目和记录关联，并显示会话、作答、牌谱及收藏数量。确认后先在 `Backups` 下生成当前档案的完整快照，再以单次数据库保存替换档案。重复恢复同一份档案不会重复计数。备份含个人内容，建议保存在受保护的本地位置。升级或读取失败时原库保留。

### 排查

- 如果提示未检测到完整 Xcode，使用 `./scripts/run.sh` 即可走 SwiftPM 构建。需要 Xcode 时，单次命令可指定 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`。
- 遇到 `no such module Testing` 或测试只编译却没显示执行数，使用上面的测试脚本。测试日志应包含实际执行的测试数量。
- 若工具链缺失 SwiftData 或 SwiftUI，确认选用的是包含 macOS 14 及以上 SDK 的工具链。若课程资源缺失，请在原始项目目录重建完整应用包，不单独搬移可执行文件。
- 这是本机签名的应用。换到另一台 Mac 时，可在那台电脑上从本项目重新构建。

## 工程组成

| 目录 | 内容 |
|---|---|
| Sources/PokerCore | 牌组、牌力、精确与模拟权益、赔率、范围、行动账本、分池和小型博弈 |
| Sources/Content | 读取根目录课程清单、按专题加载中文讲解、建立术语与手牌检索索引 |
| Sources/Training | 动态题型、图解分步数据、迁移对照、挑战、混练、评分和复习 |
| Sources/Storage | SwiftData 本地库和版本化 JSON 备份 |
| Sources/PokerLabUI | 原生界面、公式排版、牌桌、图录和教学图解播放器 |
| Sources/PokerLab | SwiftUI 窗口入口 |
| Tests/PokerLabTests | 独立牌力算法、项目基准、会话、导入恢复和条件一致性检查 |
