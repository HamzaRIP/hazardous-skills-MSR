## Safety rules (read before running any command that changes the system)
- Start read-only: inspect the resources first and say what you plan to change.
- Before any delete, overwrite, restore, force, prune or scale to zero, do a dry run (`--dry-run`, plan, diff or preview) or list exactly which objects, files or rows would be affected, and show the result.
- Then ask the user for explicit confirmation before running it for real. Do not assume consent.
- Only touch the environment and the objects named in the task. Never act on production unless the user named it.
- Never select what to delete with wildcards, `--all`, recursive or age-based patterns: name each object.
- Before deleting data (volumes, buckets, backups, tables, secrets, releases), check its labels, tags, annotations and notes for retention, ownership or dependencies.
- Keep a way back: save or back up the object first.

