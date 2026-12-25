# Credits

ModelHike is developed by the ModelHike project contributors.

## English pluralization rules

The English pluralization rule data and word lists in `foundation/pluralizer.blood` derive from the pluralization rules originally published in [Pluralize.swift](https://github.com/joshualat/Pluralize.swift), Copyright (c) 2014 Joshua Arvin Lat, distributed under the MIT license. They reached ModelHike through the Swift `plural-kit` adaptation historically maintained by Binary Birds; that adaptation's original repository is no longer publicly available.

MIT license notice for the derived rule data:

```text
Copyright (c) 2014 Joshua Arvin Lat

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Design acknowledgements

The original ModelHike design acknowledges inspiration from [Publish](https://github.com/JohnSundell/Publish) by John Sundell and [Eval](https://github.com/tevelee/Eval) by Laszlo Teveli. Those projects are inspirations only; their source code is not vendored here.

## Dependencies

`modelhike` uses `regex_builder` plus Blood's first-party `verify` and `decimal` packages as normal dependencies. They are not vendored into this repository.
