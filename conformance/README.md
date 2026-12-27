# Conformance

`run.sh` runs mimic on the MIME types of web-platform-tests and fails if one gives another result. It needs an installed Rattle
toolchain 0.27.376.

| File | Cases | What is compared |
|---|---|---|
| `mime-types.json` | 77 | What the type is once it is read and written, or that it is none |
| `generated-mime-types.json` | 881 | The same |
| `mime-groups.json` | 146 | Whether it is in the groups JSON, XML, HTML and JavaScript. mimic does not have the file's other groups |

- Each type that is read is also written and read again, and has to be equal.
- The inputs are text, and mimic reads bytes. A character up to U+00FF is the byte of its number, and one above it is 0x7F.
- `mime-types.json` also says which encoding a type names and whether a browser shows it. That is not compared: mimic has neither.

The files are those of `mimesniff/mime-types/resources/` in [web-platform-tests](https://github.com/web-platform-tests/wpt) at commit
`6b199f22bf686136202e5c769181b37d5eff4fea`, unchanged, with its licence, `LICENSE.md`. `SHA256SUMS` pins each file. None of this
folder is part of the can.
