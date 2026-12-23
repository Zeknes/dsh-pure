/// Plugin links, theme receipts and the GitHub sign-in capability endpoint.
const shareHostOrigin = 'https://go.chimneys.ai';

/// Links from before the domain migration use the same Worker and bucket.
const legacyShareHostOrigin = 'https://go.dshtui.com';

/// Receipts from either domain identify the same catalog.
String currentShareHostOrigin(String origin) => origin == legacyShareHostOrigin ? shareHostOrigin : origin;
