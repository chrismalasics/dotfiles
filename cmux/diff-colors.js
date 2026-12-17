// Colours for cmux's diff viewer, tuned for strong green-weak (deutan) vision.
// Deleted lines are red with a striped edge, added lines a bluish green with
// a solid edge. Keep the line and word backgrounds in sync with git/delta.gitconfig.
// Applied by diff-colors.sh. Written against cmux 0.65.2's page structure; if
// that changes, the viewer just falls back to its own colours.
(() => {
  if (location.protocol !== 'cmux-diff-viewer:') return 'not a diff viewer';
  if (window.__diffColors) return 'ok';
  if (!document.documentElement) return 'not ready';
  // cmux also uses slot 9 for Markdown lists. Read the original inline value,
  // not the computed colour from our override. diff-colors.sh retries on load.
  const deletion = document.documentElement.style.getPropertyValue('--cmux-diff-deletion-fg-dark').trim();
  if (!/^#[0-9a-f]{6}$/i.test(deletion)) return 'not ready';
  window.__diffColors = true;

  const page = new CSSStyleSheet();
  page.replaceSync(`:root {
    --cmux-diff-addition-fg-light: #5ce8d8 !important;
    --cmux-diff-addition-fg-dark: #5ce8d8 !important;
    --cmux-diff-deletion-fg-light: #ff5a3c !important;
    --cmux-diff-deletion-fg-dark: #ff5a3c !important;
  }`);
  document.adoptedStyleSheets = [...document.adoptedStyleSheets, page];

  const lines = new CSSStyleSheet();
  lines.replaceSync(`
    [data-line-type='change-deletion'] { --diffs-computed-diff-line-bg: #a10d00 !important; }
    [data-line-type='change-addition'] { --diffs-computed-diff-line-bg: #007564 !important; }
    [data-line-type='change-deletion'] [data-diff-span] { background-color: #5c0800 !important; }
    [data-line-type='change-addition'] [data-diff-span] { background-color: #004d42 !important; }
    [data-line-type^='change-'] [data-diff-span] { text-decoration: underline !important; }
    [data-line][data-line-type^='change-'],
    [data-line][data-line-type^='change-'] span,
    [data-column-number][data-line-type^='change-'] { color: #f5f5f5 !important; }
    /* Keep the deletion red off unchanged lines. */
    [data-line][data-line-type^='context'] span[style*='${deletion}' i] { color: #eaeaea !important; }
    /* Edge bar: striped = deleted, solid = added. */
    [data-column-number][data-line-type^='change-']::before { width: 7px !important; }
  `);
  // Each file draws itself in its own shadow root, so watch those too and add the
  // colours once its lines are there.
  const seen = new WeakSet();
  const paint = () => {
    for (const el of document.querySelectorAll('diffs-container')) {
      const root = el.shadowRoot;
      if (!root) continue;
      if (!seen.has(root)) {
        seen.add(root);
        observer.observe(root, { childList: true, subtree: true });
      }
      if (root.querySelector('[data-line]') && !root.adoptedStyleSheets.includes(lines)) {
        root.adoptedStyleSheets = [...root.adoptedStyleSheets, lines];
      }
    }
  };
  // Files are added to the page as you scroll.
  const observer = new MutationObserver(paint);
  observer.observe(document, { childList: true, subtree: true });
  paint();
  return 'ok';
})()
