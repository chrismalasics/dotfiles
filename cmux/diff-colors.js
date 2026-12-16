// Colours for cmux's diff viewer, for red-green colour deficiency.
// cmux paints changed lines with a faint tint of the same orange and teal it
// uses for syntax colours. Here the background alone says what changed: deleted
// is red, added is a bluish green, and text on both is near-white. Tuned for
// strong green-weak (deutan) vision, which still tells blue from yellow well: the
// red has no blue in it and the green has a lot. Keep that if you change them.
// Applied by diff-colors.sh. Written against cmux 0.65.2's page structure; if
// that changes, the viewer just falls back to its own colours.
(() => {
  if (location.protocol !== 'cmux-diff-viewer:') return 'not a diff viewer';
  if (window.__diffColors) return 'ok';
  if (!document.documentElement) return 'not ready';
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
    [data-line][data-line-type^='change-'],
    [data-line][data-line-type^='change-'] span,
    [data-column-number][data-line-type^='change-'] { color: #f5f5f5 !important; }
    /* The syntax orange is too close to red, so unchanged text never uses it. */
    [data-line][data-line-type^='context'] span[style*='#ff7f2a' i] { color: #eaeaea !important; }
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
