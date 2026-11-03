/* Peek 的屏幕预览与打印共用渲染完成信号。 */
const printing = document.body.dataset.print === 'true';
const markdown = document.body.dataset.markdown === 'true';
const codeWrap = document.body.dataset.codeWrap === 'true';
const appearance = matchMedia('(prefers-color-scheme: dark)');
const diagrams = [];
function theme() {
  document.documentElement.classList.toggle('darkmode', !printing && appearance.matches);
}
theme();

function loadScript(name) {
  return new Promise((resolve, reject) => {
    const script = document.createElement('script');
    script.src = `peek-resource://bundle/Preview/js/${name}.js`;
    script.onload = resolve;
    script.onerror = () => reject(new Error(`Cannot load ${name}`));
    document.head.append(script);
  });
}

async function renderDiagrams() {
  if (!diagrams.length) return;
  mermaid.initialize({startOnLoad: false, securityLevel: 'strict',
    theme: !printing && appearance.matches ? 'dark' : 'default',
    flowchart: {htmlLabels: false}, themeVariables: {fontFamily: '-apple-system, PingFang SC, sans-serif'}});
  for (let index = 0; index < diagrams.length; index++) {
    const {element, source} = diagrams[index];
    const {svg} = await mermaid.render(`peek-diagram-${index}`, source);
    // Mermaid strict 模式已用 DOMPurify 清理 SVG，不接收文档原始 HTML。
    // 按 HTML 解析：标签含 <br/> 时 Mermaid 输出不闭合的 <br>，按 XML 严格解析会报错截断。
    const parsed = new DOMParser().parseFromString(svg, 'text/html');
    element.replaceChildren(document.importNode(parsed.querySelector('svg'), true));
  }
}

// 代码文件：整份高亮后按行拆开，跨行的 span 在行尾闭合、下一行重新打开；行号用 CSS 计数器，复制时不带。
function renderCodeFile() {
  const code = document.querySelector('pre.code-file code');
  const language = code.className.slice('language-'.length);
  const html = hljs.getLanguage(language)
    ? hljs.highlight(code.textContent.replace(/\n$/, ''), {language, ignoreIllegals: true}).value
    : code.innerHTML.replace(/\n$/, '');
  const lines = [];
  const open = [];
  let line = '';
  for (const token of html.split(/(<span[^>]*>|<\/span>|\n)/)) {
    if (token === '\n') {
      lines.push(line + '</span>'.repeat(open.length));
      line = open.join('');
      continue;
    }
    if (token.startsWith('<span')) open.push(token);
    else if (token === '</span>') open.pop();
    line += token;
  }
  lines.push(line);
  code.classList.add('hljs');
  code.style.setProperty('--gutter', `${String(lines.length).length}ch`);
  code.innerHTML = lines.map(line => `<span class="line"><span>${line}</span></span>`).join('');
}

// 开启代码换行时只在空白处折行：每段非空白文字包成不折行的 span。
function keepWords(code) {
  const walker = document.createTreeWalker(code, NodeFilter.SHOW_TEXT);
  const nodes = [];
  while (walker.nextNode()) nodes.push(walker.currentNode);
  for (const node of nodes) {
    node.replaceWith(...node.data.split(/(\s+)/).filter(Boolean).map(part => {
      if (/^\s/.test(part)) return part;
      const word = document.createElement('span');
      word.className = 'word';
      word.textContent = part;
      return word;
    }));
  }
}

window.peekReady = (async () => {
  if (!markdown) {
    renderCodeFile();
    if (codeWrap) keepWords(document.querySelector('pre.code-file code'));
    return true;
  }
  // 按 GitHub 规则给标题生成锚点 id，让 [跳转](#标题) 有目标；重名依次加 -1、-2。
  const slugs = new Map();
  for (const heading of document.querySelectorAll('#write :is(h1, h2, h3, h4, h5, h6):not([id])')) {
    const base = heading.textContent.trim().toLowerCase()
      .replace(/[^\p{L}\p{M}\p{N}\p{Pc} -]/gu, '').replace(/ /g, '-');
    if (!base) continue;
    const count = slugs.get(base) ?? 0;
    slugs.set(base, count + 1);
    heading.id = count ? `${base}-${count}` : base;
  }
  for (const quote of document.querySelectorAll('blockquote')) {
    const paragraph = quote.firstElementChild;
    const first = paragraph?.firstChild;
    if (first?.nodeType !== Node.TEXT_NODE) continue;
    const match = first.textContent.match(/^\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\](?:\s|$)/);
    if (!match) continue;
    first.textContent = first.textContent.slice(match[0].length);
    const alert = document.createElement('div');
    alert.className = `markdown-alert markdown-alert-${match[1].toLowerCase()}`;
    const title = document.createElement('p');
    title.className = 'markdown-alert-title';
    title.textContent = match[1][0] + match[1].slice(1).toLowerCase();
    alert.append(title, ...quote.childNodes);
    quote.replaceWith(alert);
  }
  for (const table of document.querySelectorAll('table')) {
    const wrapper = document.createElement('div');
    wrapper.className = 'table-scroll';
    table.replaceWith(wrapper);
    wrapper.append(table);
  }
  for (const checkbox of document.querySelectorAll('input[type=checkbox]')) {
    checkbox.closest('ul')?.classList.add('cb');
  }
  for (const code of document.querySelectorAll('pre code')) {
    if (code.classList.contains('language-mermaid')) {
      const element = document.createElement('div');
      element.className = 'mermaid-diagram';
      const source = code.textContent;
      code.parentElement.replaceWith(element);
      diagrams.push({element, source});
    } else if (code.className.includes('language-')) {
      hljs.highlightElement(code);
    }
  }
  if (codeWrap) document.querySelectorAll('pre code').forEach(keepWords);
  renderMathInElement(document.getElementById('write'), {
    delimiters: [{left: '$$', right: '$$', display: true}, {left: '$', right: '$', display: false}],
    throwOnError: false, trust: false
  });
  if (diagrams.length) {
    await loadScript('mermaid.min');
    await renderDiagrams();
  }
  await document.fonts.ready;
  await Promise.all([...document.images].map(image => {
    if (image.complete) return Promise.resolve();
    return new Promise(resolve => { image.onload = resolve; image.onerror = resolve; });
  }));
  // 强制布局，不依赖离屏窗口或锁屏时会被暂停的 requestAnimationFrame。
  document.getElementById('write').getBoundingClientRect();
  return true;
})();
window.peekReady.catch(error => { window.peekRenderError = String(error); });
appearance.addEventListener('change', () => {
  theme();
  window.peekReady = window.peekReady.then(renderDiagrams);
  window.peekReady.catch(error => { window.peekRenderError = String(error); });
});
