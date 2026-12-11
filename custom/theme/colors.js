// Fork colour overrides, merged into the n-* palette by tailwind.config.js.
// n-brand reads --brand (set by custom/theme/tindre.css in the dashboard) and falls back to
// Chatwoot's blue everywhere else (widget, portal, auth pages).
export const colors = {
  n: {
    brand: 'rgb(var(--brand, 39 129 246) / <alpha-value>)',
  },
};
