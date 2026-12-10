# Building and using the customized eSpeak NG

This fork builds the eSpeak NG used by matcha-tts. It is built here, and matcha only consumes the
result (the shared library and its data folder); matcha contains no eSpeak build code.

A model is tied to the exact eSpeak build its training corpus was phonemized with. Building a
different version of this branch means re-phonemizing the corpus and training again.

## Branches

| Branch           | Contents                                                                           |
| ---------------- | ---------------------------------------------------------------------------------- |
| `master`         | `upstream/master` plus bug fixes that are, or will be, proposed upstream            |
| `fix/<name>`     | one upstream bug fix each, branched from `upstream/master`; pull requests go from here |
| `customizations` | `master` plus the matcha customizations below; this is what matcha uses              |

Updating to a newer upstream:

```bash
git fetch upstream
git checkout master && git merge upstream/master      # or rebase, if the fixes were not merged upstream
git checkout customizations && git rebase master
```

Fixes that upstream has merged drop out of the rebase on their own.

## Customizations

| What                                  | Where                                       | Why                                                                                      |
| ------------------------------------- | ------------------------------------------- | ---------------------------------------------------------------------------------------- |
| No word for Roman numerals (en, fr, de) | `_roman` commented out in `dictsource/{en,fr,de}_list` | "Henry III" is read "Henry three", not "Henry Roman three" (like ro, es, pt, it already do) |
| Romanian rules from RoLEX             | `dictsource/ro_rules`                       | `ce/ci/che/ge/gi/ghe` before `a`/`u`, `ui` before `e`                                     |
| RoLEX pronunciations                  | `dictsource/extra/ro_listx`                 | generated, do not edit; words where the rules disagree with RoLEX                         |
| Manual Romanian overrides             | `dictsource/ro_extra`                       | edited by hand; wins over `ro_listx`, `ro_list` and `ro_rules`                            |
| `<lang>_extra` support in the build   | `cmake/data.cmake`                          | the CMake data build did not copy `<lang>_extra` files, so they were ignored              |
| RoLEX tooling and reports             | `matcha/`                                   | regenerates `ro_listx`                                                                    |
| Tests                                 | `tests/customizations.test`                 | checks the behaviour above                                                                |

Within a dictionary, eSpeak compiles the files in this order, and a later entry wins:
`ro_listx`, `ro_list`, `ro_emoji`, `ro_extra`.

## Building

Requirements: `cmake`, a C compiler, `make`. Build on the same distribution (or one with an older
glibc) as the machines that run matcha, so the library loads there.

```bash
cmake -B build-matcha \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_SHARED_LIBS=ON \
  -DUSE_LIBPCAUDIO=OFF -DUSE_LIBSONIC=OFF -DUSE_MBROLA=OFF
cmake --build build-matcha -j$(nproc)
cmake --build build-matcha --target data
```

- `BUILD_SHARED_LIBS=ON` is required: the default is a static library, and phonemizer needs
  `libespeak-ng.so`.
- Audio output, libsonic and MBROLA are off, so the library only depends on the C/C++ runtime
  (libc, libm, libstdc++, libgcc_s). phonemizer only uses text-to-phoneme conversion.

Run the tests (upstream's tests plus `tests/customizations.test`):

```bash
cmake --build build-matcha --target tests
ctest --test-dir build-matcha -j$(nproc) --output-on-failure
```

Install into a self-contained folder:

```bash
cmake --install build-matcha --prefix dist/espeak-ng
git rev-parse HEAD > dist/espeak-ng/BUILD_COMMIT
```

This gives:

```
dist/espeak-ng/
  bin/espeak-ng                    the CLI, for checks and tests
  lib/libespeak-ng.so*             the library phonemizer loads
  share/espeak-ng-data/            phoneme tables, voices and every *_dict
  BUILD_COMMIT                     the commit of this repo the build came from
```

Tag the commit a model is trained with, so it can be rebuilt exactly:

```bash
git tag matcha-v26
git push origin matcha-v26
```

Building the same commit again produces the same dictionaries, so a lost build can be recreated
without retraining.

## Using the build from matcha

The library and the data folder must come from the same build. Compiled data is tied to the code
that compiled it, so do not mix this data with the system library or the other way round.

The data folder holds every dictionary, so the language switches eSpeak makes for some words and
letters (for example to `en_dict` for "football" in French, or to `ko_dict` for U+A700..U+D7FF)
always find their dictionary. No dictionaries need to be copied by hand.

Point phonemizer at the build before creating any backend:

```python
from phonemizer.backend.espeak.wrapper import EspeakWrapper

EspeakWrapper.set_library("/path/to/dist/espeak-ng/lib/libespeak-ng.so")
EspeakWrapper.set_data_path("/path/to/dist/espeak-ng/share/espeak-ng-data")
```

Or with environment variables:

```bash
export PHONEMIZER_ESPEAK_LIBRARY=/path/to/dist/espeak-ng/lib/libespeak-ng.so
export ESPEAK_DATA_PATH=/path/to/dist/espeak-ng/share/espeak-ng-data
```

Use the CLI from the same build for any check that runs `espeak-ng` directly:

```bash
LD_LIBRARY_PATH=dist/espeak-ng/lib dist/espeak-ng/bin/espeak-ng \
  --path=dist/espeak-ng/share/espeak-ng-data -v ro -q --ipa "copii"
```

Record `BUILD_COMMIT` with every trained checkpoint, and refuse to serve a model with a different
build.

## Changing a pronunciation

- One Romanian word: edit `dictsource/ro_extra`, then rebuild the data
  (`cmake --build build-matcha --target data`).
- Romanian rules (`ro_rules`, `ro_list`), or after updating to a newer upstream: regenerate
  `ro_listx`, so it only keeps the words the rules still get wrong. This needs a Python with
  phonemizer, and takes under a minute:

  ```bash
  PYTHON=/path/to/venv/bin/python matcha/build_ro_listx.sh
  ```

  It downloads RoLEX once into `.cache/rolex`, rebuilds `build-matcha`, rewrites
  `dictsource/extra/ro_listx` and `matcha/reports/`, and rebuilds the data. Review the diff
  before committing.
- Any language: add a case to `tests/customizations.test`, then run `ctest`.

Check a word quickly:

```bash
ESPEAK_DATA_PATH=$(pwd)/build-matcha build-matcha/src/espeak-ng -v ro -q -x --ipa "copii"
```

Any of these changes means a new build, so the corpus has to be phonemized again and the model
retrained.
