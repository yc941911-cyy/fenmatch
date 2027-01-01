# FenMatch · 订单对账

把两张 CSV 变成一份可以逐行核实的差异清单。订单应收 96 元，流水只有 91 元？点击单号，直接定位到两张原表的第 4 行和第 5 行。

FenMatch 是一个只依赖 MoonBit 标准库的对账库，同时提供离线网页和命令行。它用整数分计算金额，保留单号前导零，把重复订单、重复流水、缺失记录和金额差异分开呈现。仓库中的订单与流水均为虚构。

## 先看一次完整核对

**下载网页**　打开 [GitHub Releases](https://github.com/yc941911-cyy/fenmatch/releases)，在版本的 Assets 中选择 `FenMatch.html`，保存后双击打开。网页内置示例和模板，无需安装开发工具。希望自行编译时，可直接跳到下方的「从源码运行」。

拿到构建好的 **FenMatch.html** 后，直接在现代浏览器里打开。页面启动时会载入[订单表示例](examples/orders.csv)和[流水表示例](examples/payments.csv)，开启拆款和退款合并。可以断网使用。

1. 先看「待核对」。示例有 13 行订单、14 行流水，共 13 组，9 组核平，4 组待核对。
2. 点 `000314`，核查原始金额和起始行。再切到「全部」搜索 `R09`，看 `000319` 的 158.00 元收款和 −158.00 元退款如何抵消。
3. 在「待核对」中按类型筛选，选择「导出报告 → 当前筛选 · CSV」。导出范围覆盖全部筛选结果，包含翻页后的记录。完整 JSON 另含原始金额与流水号。
4. 使用自己的文件时，点击「导入 CSV」，核实每张表的列名，再决定是否允许合并。可从导入窗口下载两张模板。「清空」会回到示例，设备上已下载的文件仍会保留。

| 待核对单号 | 原表证据 | 建议复核 |
| --- | --- | --- |
| `000314` | 订单第 4 行应收 96.00，流水第 5 行实收 91.00 | 查明相差 5.00 元的原因，确认手续费口径 |
| `000315` | 订单第 5 行，流水无对应记录 | 检查结算日期和导出范围 |
| `000317` | 订单第 7、8 行重复，流水第 7 行只出现一次 | 排除重复导出，先别把两笔订单相加 |
| `000324` | 流水第 15 行，订单无对应记录 | 核对商户单号与订单筛选条件 |

这批数据只有 10 组能直接比较。应收合计 **1,183.50**，实收合计 **1,178.50**，净差额 **−5.00**。另外 3 组缺少对应记录或有歧义，未进入这两个合计。

## 从源码运行

安装 [MoonBit 工具链](https://www.moonbitlang.com/download)。在仓库根目录执行下面的命令即可运行纯 MoonBit 示例，打印 4 组内置数据的 JSON。

```sh
moon run cmd/main --target wasm-gc
moon test --target wasm-gc --deny-warn
```

构建网页或运行命令行还需要 Node.js，推荐 24。项目没有 npm 依赖，无需安装包。若工具链安装在自定义目录，请将 `MOON_HOME` 指向包含 `bin` 和 `lib/core` 的 SDK 根目录。

```sh
npm run build
node tools/cli.mjs examples/orders.csv examples/payments.csv --split
node tools/cli.mjs examples/orders.csv examples/payments.csv --split --format csv --only-review --output review.csv
```

第一条命令生成 `dist/FenMatch.html` 和命令行使用的 JS 模块。请打开该成品，`web/index.html` 是构建模板。第二条命令向标准输出写完整 JSON。第三条命令新建只含 4 组异常的表格，若目标文件已存在则退出并保留原文件。

### 在 MoonBit 中调用

[可运行示例](cmd/main/main.mbt)及其 [moon.pkg](cmd/main/moon.pkg) 演示了同一模块内的导入方式。下面的最小用例展示了一笔分两次付清的订单。

```mbt check
test "two unique payments settle one order" {
  let orders = "订单号,应收金额\n0001,120.00"
  let payments = "商户订单号,流水号,实收金额\n0001,T1,80\n0001,T2,40"
  let report = @fenmatch.reconcile(orders, payments, split=true)
  assert_eq(report.summary.matched, 1)
  assert_eq(report.summary.received, "120.00")
  assert_eq(report.findings[0].payments[1].line, 3)
}
```

- `parse_sheet` 解析原始文本并保留起始物理行号。`layout(sheet, payment=true)` 返回流水表列名建议。
- `reconcile` 接受两张表的文本，返回 `Report`。文件结构或列映射出错会抛出 `InputError`。示例程序展示了如何捕获它。单行数据问题则出现在报告里。
- `report.to_csv(review_only=true)` 导出待核对项，`rows_csv` 接受自定义筛选的明细。查看[公开接口](pkg.generated.mbti)了解所有参数与字段。
- `parse_fen` 将合法金额转成 `Int64?`。`format_fen` 把整数分格式化为两位小数字符串。

### 命令行选项

| 选项 | 用途 |
| --- | --- |
| `--order-id`、`--due` | 指定订单表的单号列和应收列，参数为原表头名称 |
| `--payment-id`、`--paid`、`--reference` | 指定流水表的订单号列、实收列和唯一流水号列 |
| `--order-sep`、`--payment-sep` | 各自选择 `auto`、`comma`、`semi` 或 `tab` |
| `--split` | 允许按订单合并不同流水号的收款和负数退款 |
| `--no-reference` | 显式不使用流水号校验，和 `--split`、`--reference` 互斥 |
| `--format`、`--only-review` | 默认 `json`，也可选 `csv`。仅 CSV 可只导出待核对项 |
| `--output`、`--fail-on-review` | 指定新文件路径，有待核对项时可要求退出码为 2 |

正常完成返回 0，输入、参数或写入错误返回 1。启用 `--fail-on-review` 且有异常时，程序先写报告再返回 2。用 `node tools/cli.mjs --help` 查看选项。

## 数据约定

- 两张表使用同一币种、账期、订单号和金额口径。订单表每单一行，至少有订单号和应收金额。流水表每笔交易一行，至少有商户订单号和实收金额。`id`、`order_id`、`due`、`paid` 等中英文表头可自动识别。需要的列有歧义时须手动选择，详见[列名规则](columns.mbt)。
- 文件为 UTF-8，可带 BOM。首条非空记录为表头，支持逗号、分号和制表符。字段可用双引号包围，字段内部的双引号写成两个双引号。支持 LF、CRLF、CR 和引号内换行。行号从 1 开始，表头、空行和引号内换行均占物理行。
- 单号去掉两端空白后按文本精确匹配，区分大小写。`01` 和 `1` 是不同订单。空单号逐行报错，避免两条无编号的记录被误配。单号和流水号最多 256 个 UTF-16 码元。导出前已丢失的前导零无法推断。
- 金额以元为单位，可有正负号，整数部分 1 至 10 位，小数部分可省略或保留 1 至 2 位。`12`、`+12.3`、`-0.01` 有效。千位分隔符、货币符号、科学计数法以及超过两位小数的金额会被标记，程序不会替用户四舍五入。
- 默认逐笔核对。若能唯一识别流水号列，程序会检查其在整张流水表中的唯一性。请手动确认存在多个候选列时要用的列。开启合并必须指定或识别出流水号列。空流水号或重复流水号会阻止相关订单进入合计。重复的订单行永不自动合并。
- 每表最多 50,000 条数据、128 列，单条逻辑记录最多 262,144 个字符，换行按一个字符计。网页和 CLI 每文件最多 8 MiB，库入口每表最多 8,388,608 个 UTF-16 码元。分批时请将同一订单的记录放在同一批，并另行排查跨批次的重复流水号。

## 如何理解结果

| `status` | 含义 | 纳入合计 |
| --- | --- | --- |
| `invalid` | 缺少有效单号、金额或所选流水号无效 | 否 |
| `duplicate` | 重复订单、重复流水号或未确认的多笔流水 | 否 |
| `extra` | 有流水，缺订单 | 否 |
| `unpaid` | 有订单，当前表缺流水 | 否 |
| `delta` | 两侧可比，金额不同 | 是 |
| `ok` | 两侧可比，金额相同 | 是 |

每组按上表顺序选择主状态，`notes` 保留具体原因。`summary.review` 为除 `ok` 外的组数。缺流水只能说明当前表中没有找到记录，是否付款需要回看业务系统。

`delta` 为实收减应收。`net` 是可比组的差额之和，`gross` 是各组差额绝对值之和。一单多 1 元、另一单少 1 元时，净差额为零，绝对值合计仍有 2 元。若 `comparable` 为 0，网页将合计显示为横线，JSON 中的合计是空集合的 `"0.00"`。

金额字段在 JSON 中用十进制字符串表示，明细中无法确定的金额字段会省略。CSV 使用 UTF-8 BOM 和 CRLF。为减少表格软件自动转换的风险，部分单号会加前置单引号。要精确保留单号请使用 JSON。网页详情最多预览每侧前 100 条记录，完整 JSON 保留所有证据。

## 验证与维护

```sh
moon fmt --check
moon check --target wasm-gc --deny-warn
moon check --target js --deny-warn
npm test
node tools/benchmark.mjs
moon package --list
```

在 Windows 上，较深的解压目录可能使 MoonBit 编译标准库时遇到路径长度限制。若 `moon package --list` 报 `Sys_error` 或 `Invalid argument`，可将项目解压到较短的目录，或通过 `moon package --list --target-dir C:\tmp\fenmatch-build` 指定一个较短的可写构建路径。

`npm test` 在 Wasm GC 和 JS 上执行同一套 MoonBit 测试，再构建网页并运行 Node 集成测试。其中一项用独立的 BigInt 计算校验 2,500 组乱序拆款和退款。容量测试构造两张各 50,000 行、顺序相反的表，检查合计、行号、导出数量和超限拒绝。耗时随机器而变。[GitHub Actions 配置](.github/workflows/ci.yml)也会执行检查并将单文件网页保存为构建产物。

## 使用边界与许可

网页在本地处理文件，不发起网络请求，不把导入内容写入浏览器存储。报告可能包含单号、流水号和原始金额，请按需保管。提交问题时只提供能复现现象的虚构小样。请勿上传真实订单、支付文件或凭据。

项目用于人工复核。手续费、取消单、跨期结算和汇率需先由使用者统一口径。程序不会访问支付账户、发起交易或改写源表。

项目采用 [MIT 许可](LICENSE)。解析、金额计算、核对与导出逻辑由 MoonBit 实现。开发使用了 OpenAI Codex 辅助编写代码、测试和文档。构建后网页的「使用说明 → 开源许可」包含本项目许可和随工具链提供的 MoonBit 核心库许可与声明。
