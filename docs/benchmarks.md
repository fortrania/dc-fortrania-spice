# Benchmarks

What was last measured of the translation's speed, and nothing older:
each table here is of one run, named with it, and is replaced when the
race is run again, which is after each refresh to a new Fortrania.
What a run before it gave is in this file's history.

## The toolkit's test program, translated and native

The toolkit's own test program, every family of its tests one after
another in one process with their files on disk: the translation, and
the same sources built natively by the reference compiler. How the
race is run and what each column is: [`tools/translation/README.md`](../tools/translation/README.md).

| | |
|---|---|
| Run | the workflow `Race`, run 53215398697, 2027-01-01, three rounds |
| Machine | a hosted one: Intel Xeon Platinum 8573C, Linux on x64 |
| Translation | Fortrania 0.1.0-ci.344, on .NET 10 |
| Native | gfortran 15.2.0 |

The fastest round of each:

| Program | By the clock | In the program | In the kernel | Most memory |
|---|---|---|---|---|
| Native, `-O2` | 149.4 s | 114.3 s | 35.1 s | 399 MB |
| Native, `-O3` | 150.0 s | 115.2 s | 34.7 s | 399 MB |
| Native, `-O3 -march=native` | 146.1 s | 111.4 s | 34.6 s | 399 MB |
| Translated | 135.0 s | 132.8 s | 5.7 s | 576 MB |

- **By the clock the translation is ahead**, by 8 to 10 in a hundred:
  it spends a sixth of the native build's time in the kernel, where
  the files are read and written.
- **In computation alone it is behind, by 7 to 10 in a hundred.** Of
  its 132.8 seconds in the program, 10.1 are the platform compiling
  9,348 methods as they are first run, which a native build did before
  it ran; the 122.6 left stand beside the native build's 111.4 to
  115.2.
- **It holds 177 MB more at its most.**
- **All 400 families of tests pass in both.**
