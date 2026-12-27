# 课程与教学表维护

## 增加同类练习

[最小关卡样例](examples/level.json) 演示如何复用 A202 的训练引擎。这个样例单独保存在文档目录，应用的正式 144 关不包含它。

1. 选择新且稳定的关卡 ID，在项目根目录的 PokerLab-Levels.json 中追加关卡记录。保留原 ID 和已有得分的对应关系。
2. 用 generator 指向现有题型。例如示例中的 A209 使用 A202 的下注、有效筹码和精度规则。没有 generator 时使用关卡自身的 ID。仅限核对口径、输入和教学目标相同的内容复用。
3. 在对应专题中按教学顺序放置关卡，并在一个工程批次中登记一次新 ID。概念和关联关卡按现有稳定 ID 链接。每个概念应在其主关卡的 conceptIds 中出现。
4. 运行下面的检查。标准目录数量变动时，单独审查 Smoke.swift 的固定清单断言。它用于检测原始 144 关交付包的意外变动。

```sh
swift run -c release ContentCheck A209
swift run -c release ContentCheck --report
```

新增一种题型时，在 Sources/Training/Topics 的对应专题里构造合法输入，在 PokerCore 放置可独立复算的规则，按顺序写出假设、作答项、计算步骤和可接受依据。题干不得从 testFixtures.expected 或 concept.example 抽取。单条件变式从同一随机流重放，只改变指定的自变量，派生量随之重算。比较题会把变式中的一个可核验步骤并入迁移题。

## 图录和关卡顺序

[课程顺序](../Sources/Training/Course.swift)依次读取 areas、modules、levels 的原始顺序。调整时要保持训练区、专题和关卡 ID 稳定，依靠显示顺序进行编排，避免因难度改变打乱先后关系。每关的 task 用一句话说明这次要做的事，题名与任务会一起显示在专题页。

每关先展示直接引入的核心概念，其他概念在折叠区中。可以在 CourseTerms 指定优先展示的概念编号。原始清单中的 routes 和 routeId 仅供历史兼容，新增关卡无需填写，界面也不提供独立路线入口。变更后运行 `scripts/swift-tests.sh --filter Course` 和 `POKERLAB_COURSE_CHECK=1 scripts/check-ui.sh`。

## 为题目设置作答约束

在题面明确说明固定选择数量时才填写字段的 `requiredCount`。A101 基于七张牌选五张，使用 5。多选题或矩阵可能允许空集时保留 `allowsEmpty`，不能依据标准解反推应选数量或暴露补牌数。排序题要求把选项排完，判断顺序正确与否留到提交后。

[提交检查](../Sources/Training/AnswerReadiness.swift)同时用于界面、按键和会话保存。定位指向字段、权重行或判断依据。更改结构时兼顾旧题快照与未完成草稿，可用[作答测试](../Tests/PokerLabTests/SubmissionTests.swift)复验。

## 为课程配图解

在 [VisualLessons](../Sources/Training/VisualLessons) 中编写示例。每步包括一个短标题、一句解释和一份可绘制的数据。新关卡复用已有 generator 时会自动沿用该类型的图解。概念优先使用自己的牌例，其他概念沿用主关卡的教学步骤。

- 扑克牌以实体牌 ID 表示。调用 `Rank.bestFive` 或 `Rank.outs` 计算高亮内容，牌桌行动通过 `ActionLedger` 校验。避免把原始练习答案与独立图解混在一起。
- [Illustrations](../Sources/PokerLabUI/Illustrations) 负责把数据绘制成矢量牌张、筹码、范围和统计图。列表复用末步的图形，详情页和弹窗共用播放控件。更新渲染类型时同步检查缩略图与关闭动效的单步展示。
- `scripts/swift-tests.sh --filter lessonDemo` 遍历全部关卡、概念、牌张、分池及数值约束。增删条目时同时检查 `LessonDemoTests.swift` 里的清单数量。`POKERLAB_LESSON_CHECK=1 POKERLAB_LAYOUT_CHECK=1 scripts/check-ui.sh` 生成图解样张、窗口截图与 GIF。

## 范围表

从「随机训练 → 起手牌矩阵 → 教学表 → 导入授权范围表」打开 [JSON 示例](examples/range.json)。示例仅用于本地核对，不代表均衡。提交前可查看数据来源、版本、节点、已知格数及部分行。使用导入表时选择「已导入」数据源。

- version、source 记录版本和由用户确认有权使用的来源。
- node 描述座位、人数、盲注、前注、抽水、起始有效筹码、前序行动和加到总额。金额单位为 BB。history 按时间顺序列出，多个加注要各写明总额。
- actions 是行动顺序。rows 使用 AA、AKs、AKo 等规范格名。每一行均须给出所有行动的频率，非负且合计为 1。未列的格子保持未知。表内占比的分母是已收录的合法组合数。
- 可选 ev 对象与 rows 使用相同格名、列顺序和 BB 口径。缺 EV 的行无法计算损失。程序验证结构及与目标节点的逐项匹配，不验证外部文件的所有权或求解质量。导入数据不覆盖课程内置评分规则。
- 执行混合策略时使用左闭右开的累计频率区间。读主动作时允许最高频并列。教学表 v1.0 的局部按钮位示例与 v1.1 分档练习独立使用，题面显示实际来源。

## 题目和成绩的边界

挑战的评估单位是单轮 5 道独立题。查阅提示后该次作答保留，另补同类型的独立题。3 项星级标准分别统计正确结论、正确依据、两道迁移题双对。混练、旧版综合练习与复习均不改变挑战星级。

同一手牌的顺序或显示文字不应承担身份标识。题目会保存场景数据、生成种子、判分规则、版本与可接受答案。重放 F203 时未来河牌可以不同，原决策场景不变。旧题按快照查看，变式由当前兼容引擎重新构造。更换模型或实质更新内容时应升级版本并保留旧档案。
