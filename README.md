# Interactive Novel / Mitho App

// TODO: Story to be written.

## Writing Guide

Read First: https://docs.flame-engine.org/latest/other_modules/jenny/language/language.html

Be aware that jenny.dart implementation needs to be defined as a dialect, i.e. not compatible with upstream. It is very different. Even if you have written a lot of Yarn Spinner scripts, you would still need to read Flame's (jenny.dart's) docs to know what is actually implemented.

For example:

[Declare Command](https://docs.flame-engine.org/latest/other_modules/jenny/language/commands/declare.html) needs to be top level

[Character Command](https://docs.flame-engine.org/latest/other_modules/jenny/language/commands/character.html) upstream does not have this, also needs to be top level

And more...

Since upstream Yarn Spinner tooling does not allow writing commands (and many other things) in top level. This project uses a hacky method, `__Jenny_Header` to make upstream tooling happy while in runtime strips out that node declaration and instead make everything inside top-level. So `__Jenny_Header` is not a real node, don't try to jump to or to interact with it by any methods, it won't work. Also don't "define" any other nodes in header file, because everything else is stripped out.

While upstream have different solutions to the same problem, [Visit Command](https://docs.flame-engine.org/latest/other_modules/jenny/language/commands/visit.html) is jenny's solution to stack-like node navigation. Check it out among other useful [Misc Commands Docs](https://docs.flame-engine.org/latest/other_modules/jenny/language/expressions/functions/misc.html#).

In addition to everything above, this project defined formatting attributes for rich text (**)

(**): 

- `[b]...[/b]`, `[i]...[/i]`, `[u]...[/u]`, `[s]...[/s]`

- `[color value="0xFFFF0000"]...[/color]`

- `[size value="large"]...[/size]` (supported values: `xsmall`/`xs`, `small`/`s`, `normal`/`medium`/`m`, `large`/`l`, `xlarge`/`xl`)

- `[br/]`

- `[image key="...assetKey" width=123? height=456? alt="...optional...desc" /]`

...and `<<save "...msg">>` command and `<<clearsave>>` command to handle S/L function (call conventions needed, consult definitions).

In some cases, you might need to consult source code in this project or jenny.dart for actual runtime behaviour.

## Configurable UI Content

Check out `lib/configurable_constants` and edit.
