# Shared Python for the NixOS test driver. Only explicitly tagged Bash blocks run.
''
  import re
  from pathlib import Path

  runbook = Path("${../../docs/runbooks/installation.md}").read_text()
  blocks: dict[str, str] = {}
  for tag, script in re.findall(
      r"^<!-- test:([a-z0-9-]+) -->\n```bash\n(.*?)^```$",
      runbook,
      re.M | re.S,
  ):
      assert tag not in blocks, f"Duplicate installation runbook tag: {tag}"
      blocks[tag] = script
''
