# Security

Asternod is a pre-1.0 Git client. Use a disposable repository to try destructive operations first, and keep backups of important work. Asternod runs your installed Git executable and respects local Git configuration and hooks: only open repositories you trust. It does not request or store access tokens, and it does not transmit repository contents to Quantiq Studio. Explicit Git network commands use Git's existing configured remotes and credential helpers.

Please report suspected security vulnerabilities privately via GitHub private vulnerability reporting if enabled. Do not include access tokens, proprietary source code, or personal paths in public issues. Public issues are appropriate for ordinary reproducible bugs with sanitized examples.
