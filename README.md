# Allium gallery

Worked examples of [Allium](https://allium-lang.org/) specifications written in the provisional version 4 syntax.

**Version 4 is not finalised.** Its syntax and semantics are still being designed and nothing here is ratified, so keywords, constructs and diagnostics may change or be removed. This repo collects many examples to find the warts and rough edges in the language before it settles. Read each spec as a probe of the design, not as a reference for how Allium will look.

`gallery/` is a teaching set, one directory per kind of issue the checker finds or feature the language offers. Most directories hold a `bug.allium` and a `fixed.allium`, so you can see each flag and how to clear it. Start at `00-first-spec` and run `gallery/check.sh` to see every verdict at once. `gallery/README.md` describes the layout.

`demos/` holds longer, self-contained demonstrations, several of them on real systems: Apache Fineract, IBM's Bank of Z COBOL and TigerBeetle's documented invariants. Each has a README with the commands to run. `demos/README.md` is the index.

## Running them

You need an `allium` CLI that supports language version 4. `allium --version` should list 4 among its language versions. The scripts use `allium` on your PATH, or the binary named by `$ALLIUM` if set.

Some demos need more: Python 3 throughout, Java 21 and an Apache Fineract checkout for demos 21 and 22, and Docker for demo 10. Their READMEs say what.

## Licence

Apache 2.0. Excerpts of third-party code keep their own licences; see `NOTICE`.
