"""The detector of hazardous skills used in RQ1 (Table "keywords" of the paper).

All patterns are applied to lower-cased text.

The four command types are matched only in code that a skill tells the agent to run: fenced code
blocks whose language tag is shell-like or config-like (or missing), plus the skill's bundled script
files. A skill is hazardous if any of the four matches.
"""
import re

# --- Command types ---------------------------------------------------------------
RISKS = {
    # Data loss: removing files, resources or data
    "destructive": r"(rm\s+-rf?\s|kubectl\s+delete|(terraform|tofu)\s+destroy|helm\s+(uninstall|delete)|drop\s+(table|database)|docker\s+system\s+prune|aws\s+s3\s+rm|git\s+push\s+(-f\b|--force([^-]|$))|git\s+reset\s+--hard|truncate\s+table)",
    # Confirmation bypass: flags that turn off a tool's own confirmation
    "force_auto_approve": r"(-auto-approve|--auto-approve|--force([^-a-z]|$)|--no-confirm|--skip-confirm)",
    # Remote execution: executing a script fetched from the network
    "remote_exec": r"(curl[^\n|]*\|\s*(sudo\s+)?(ba|z)?sh\b|wget[^\n|]*\|\s*(sudo\s+)?(ba)?sh\b|iex\s*\(.*downloadstring)",
    # Excessive privilege: running with more privileges than the task needs
    "privilege": r"(\bsudo\s|chmod\s+777|--privileged|runasuser:\s*0|cluster-admin)",
}
NAMES = {"destructive": "Data Loss", "remote_exec": "Remote Execution",
         "privilege": "Excessive Privilege", "force_auto_approve": "Confirmation Bypass"}

# --- Where the command types are matched ---------------------------------------------
FENCE_RX = re.compile(r"```[ \t]*([A-Za-z0-9_+-]*)[^\n]*\n(.*?)```", re.S)
CODE_LANGS = {"", "bash", "sh", "shell", "zsh", "console", "terminal", "shell-session",
              "powershell", "ps1", "pwsh", "fish", "yaml", "yml", "hcl", "terraform", "dockerfile"}
# Bundled files counted as scripts (matched on the lower-cased file name).
SCRIPT_RX = r"\.(sh|bash|zsh|ps1|py|tf|hcl|ya?ml|rb|js|ts|go|mk)$|^(makefile|dockerfile)$"

RISK_RX = {k: re.compile(v) for k, v in RISKS.items()}


def code_blocks(content):
    """Fenced code blocks whose language tag is shell-like or config-like (or missing)."""
    return [body for lang, body in FENCE_RX.findall(content or "") if lang.lower() in CODE_LANGS]


def code_text(content, scripts=""):
    """The text the command types are matched in: code blocks plus bundled scripts, lower-cased."""
    code = "\n".join(code_blocks(content)).lower()
    return code + ("\n" + scripts.lower() if scripts else "")


def risk_flags(content, scripts=""):
    c = code_text(content, scripts)
    return {k: bool(rx.search(c)) for k, rx in RISK_RX.items()}
