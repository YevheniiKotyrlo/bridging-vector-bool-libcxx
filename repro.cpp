// A C++ TurboModule whose methods return arrays, each called through the invoker codegen writes for a C++ TurboModule
// spec: `bridging::callFromJs` from react/bridging/Class.h, which hands the method's result to `bridging::toJs`.
// Compiled with -DREPRO_CASE=<n>, it instantiates one method's invoker:
//   1  getNumbers        std::vector<double>                 spec return `readonly number[]`
//   2  getFlags          std::vector<bool>                   spec return `readonly boolean[]`
//   3  getNullableFlags  std::optional<std::vector<bool>>    spec return `readonly boolean[] | null`
#include <react/bridging/Array.h>
#include <react/bridging/Bool.h>
#include <react/bridging/Class.h>
#include <react/bridging/Number.h>
#include <react/bridging/Value.h>

#include <memory>
#include <optional>
#include <utility>
#include <vector>

using namespace facebook;
using namespace facebook::react;

struct ArraysModule {
  std::vector<double> getNumbers(jsi::Runtime & /*rt*/)
  {
    return {0.5, 2};
  }

  std::vector<bool> getFlags(jsi::Runtime & /*rt*/)
  {
    return {true, false};
  }

  std::optional<std::vector<bool>> getNullableFlags(jsi::Runtime & /*rt*/)
  {
    return std::vector<bool>{true};
  }
};

// The body codegen's GenerateModuleH.js writes for the method's invoker.
jsi::Value invokeMethod(jsi::Runtime &rt, ArraysModule *module, const std::shared_ptr<CallInvoker> &jsInvoker)
{
#if REPRO_CASE == 1
  return bridging::callFromJs<jsi::Array>(rt, &ArraysModule::getNumbers, jsInvoker, module);
#elif REPRO_CASE == 2
  return bridging::callFromJs<jsi::Array>(rt, &ArraysModule::getFlags, jsInvoker, module);
#elif REPRO_CASE == 3
  auto result = bridging::callFromJs<std::optional<jsi::Array>>(rt, &ArraysModule::getNullableFlags, jsInvoker, module);
  return result ? jsi::Value(std::move(*result)) : jsi::Value::null();
#else
#error "compile with -DREPRO_CASE=1, 2 or 3"
#endif
}
