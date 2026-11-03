# Peek

macOS 本地 Markdown 阅读器：双击就能看，顺着目录翻，顺手改个错字，偶尔导出一份漂亮的 PDF。它不是写作工具。

## 功能

- 一个窗口对应一个根目录：侧栏浏览目录里的文本文件，打开文件夹时先显示 README。
- Markdown 预览：GFM 表格、任务列表、提示块，KaTeX 公式，Mermaid 图，代码高亮，标题锚点跳转。
- 其他文本和代码文件按语言高亮显示，带行号。
- 源码模式（`Cmd+E`）用来改小错误，切回预览时保存；文件被外部修改时自动刷新。
- 导出 A4 PDF（`Cmd+Shift+E`），带页码，保留链接。
- 设置：外观、正文和代码字体、字号、代码高亮主题、代码换行，以及把 Peek 设为 Markdown 默认打开方式。

## 环境要求

- macOS 26 及以上
- Xcode 26
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)：`brew install xcodegen`

## 构建与安装

```bash
./scripts/install.sh
```

脚本会用 XcodeGen 生成工程，编译 Release 版，安装到 `/Applications/Peek.app`。App 用 ad-hoc 签名，没有经过公证。

开发时也可以先运行 `xcodegen generate`，再用 Xcode 打开 `Peek.xcodeproj`。

## 第三方资源

预览样式和脚本来自 MiaoYan、Blue Topaz、Kami、Heti、highlight.js、KaTeX、Mermaid 等项目，各自的许可证和改动说明见 [`Peek/Resources/Licenses`](Peek/Resources/Licenses/NOTICE.md)。

## 许可证

[MIT](LICENSE)
