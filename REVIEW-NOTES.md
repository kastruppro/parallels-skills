# Review notes

Read before reviewing. Deliberate limitations, not new bugs.

- `parallels-ps`: a script that leaves early with `return` right after a failed command exits 0.
  The script runs in its own script block (so `param` and `using` work), and PowerShell does not
  let the caller read the block's `$?`. Wrapping the text in `try/finally` was rejected: inside
  `try`, a statement-terminating error stops the rest of the script.
- `parallels-ps`: a script file with `begin`/`process`/`end` blocks fails with a parse error. It
  never worked through the helper.
