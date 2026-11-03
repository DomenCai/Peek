/* Peek 的屏幕预览与打印共用渲染完成信号。 */
const printing = document.body.dataset.print === 'true';
const markdown = document.body.dataset.markdown === 'true';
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
    const parsed = new DOMParser().parseFromString(svg, 'image/svg+xml');
    element.replaceChildren(document.importNode(parsed.documentElement, true));
  }
}

window.peekReady = (async () => {
  if (!markdown) return true;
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
