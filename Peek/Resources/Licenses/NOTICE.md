# 随 Peek 分发的资源

- `Preview/css/{theme-light,theme-dark,typography,base}.css`、`Preview/css/hljs/peek.css`：拷贝自 MiaoYan 的 `Resources/DownView.bundle`；MIT，见 `MiaoYan.txt`。`hljs/peek.css` 是从 `base.css` 拆出的高亮规则。Typography 基于 Heti，见 `Heti.txt`。
- `Preview/js/highlight.min.js`：MiaoYan 内置的 highlight.js 11.5.1；BSD-3-Clause，见 `highlight.js.txt`。
- `Preview/css/hljs/{github,github-dark,atom-one-light,atom-one-dark,gruvbox-light-medium,gruvbox-dark-medium}.css`：highlight.js 11.5.1 官方 styles（Gruvbox 两份来自 `styles/base16/`）；BSD-3-Clause，见 `highlight.js.txt`。选择器加了 `#write` 前缀，去掉了 `pre code.hljs` / `code.hljs` 布局规则和 `background`，代码块底色沿用 `topaz.css`。
- `Preview/js/mermaid.min.js`：MiaoYan 内置的 Mermaid 11.14.0 独立包；MIT，见 `Mermaid.txt`。保留包尾的第三方版权说明，DOMPurify 双许可证全文见 `DOMPurify.txt`。不加载 ELK、PlantUML、Markmap 或 PPT。
- `Preview/js/{katex.min,auto-render.min}.js` 和 `Preview/css/katex.min.css`：MiaoYan 内置的 KaTeX 0.16.0；MIT，见 `KaTeX.txt`。CSS 的远程字体 URL 已替换为本地路径，字体取自官方 npm `katex@0.16.0` 的 `dist/fonts/`，离线可用。
- `Preview/css/topaz.css`：配色和元素样式改编自 Blue Topaz（Obsidian 主题）的默认配置；MIT，见 `BlueTopaz.txt`。
- `Print/long-doc.css`：改编自 Kami 的 `skills/kami/assets/templates/long-doc.html`；MIT，见 `Kami.txt`。没有移植封面、目录、页边距盒；A4 页边距由 NSPrintInfo 设置，页码由 PDFKit 叠印。

## 字体授权

`Print/fonts/JetBrainsMono.woff2` 拷贝自 Kami。其附带的 SIL Open Font License 1.1 明确允许与软件一起分发和嵌入，前提是保留版权和许可证；全文随 App 放在 `LICENSE-JetBrainsMono.txt`。

**不分发仓耳今楷（TsangerJinKai02）**。Kami `README_CN.md` 的授权条款注明它仅个人非商用免费、商用需另行授权；仓库未提供允许 Peek 再分发该字体的授权文件。打印正文使用 `Songti SC → STSong → Charter → Georgia → serif` 系统回退链，不复制系统字体。

## 上游地址

- MiaoYan：https://github.com/tw93/MiaoYan
- Blue Topaz：https://github.com/PKM-er/Blue-Topaz_Obsidian-css
- Kami：https://github.com/tw93/Kami
- KaTeX 0.16.0：https://registry.npmjs.org/katex/-/katex-0.16.0.tgz
- Mermaid：https://github.com/mermaid-js/mermaid
- highlight.js：https://github.com/highlightjs/highlight.js
- Heti：https://github.com/sivan/heti
- DOMPurify：https://github.com/cure53/DOMPurify
