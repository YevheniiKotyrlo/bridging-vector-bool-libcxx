# A C++ TurboModule method returning `std::vector<bool>` does not compile with libc++

`array_detail::BridgingDynamic<T>::toJs` in `packages/react-native/ReactCommon/react/bridging/Array.h` walks the container with `for (const auto &item : list)` and hands each `item` to `bridging::toJs`. With libc++, a `std::vector<bool>`'s elements are `std::__bit_const_reference<std::vector<bool>>` proxies, which no `Bridging` specialization takes, so a C++ TurboModule method returning `std::vector<bool>` fails to compile with `no matching function for call to 'toJs'`. With libstdc++ the same code compiles.

`repro.cpp` is a C++ TurboModule with three methods, each called through the invoker codegen writes for a C++ TurboModule spec, `bridging::callFromJs<jsi::Array>(rt, &T::method, jsInvoker, instance)`:

| Case | Method returns | Spec return |
| --- | --- | --- |
| numbers | `std::vector<double>` | `readonly number[]` |
| flags | `std::vector<bool>` | `readonly boolean[]` |
| nullable-flags | `std::optional<std::vector<bool>>` | `readonly boolean[] \| null` |

`repro.sh` takes `react/bridging` and `jsi` from react-native's `main` and compiles each case with `clang++ -std=c++20 -fsyntax-only`, with `-stdlib=libc++` and with `-stdlib=libstdc++`. It exits 1 while a `std::vector<bool>` case fails with libc++ for want of a `bridging::toJs`, 0 once every case compiles, and 2 when a step fails.

## Run

In Docker, from this folder, on Linux, macOS or Git Bash on Windows:

```sh
bash run-in-docker.sh
```

It runs `repro.sh` in a fresh `ubuntu:24.04` container with `clang git libc++-dev libc++abi-dev` from apt, and exits with its exit code.

On Ubuntu 24.04:

```sh
apt-get install clang git libc++-dev libc++abi-dev
bash repro.sh
```

`REACT_NATIVE_DIR=<checkout> bash repro.sh` compiles against a local react-native checkout instead of `main`, and `CXX=<compiler>` names another clang.
