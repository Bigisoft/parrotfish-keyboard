// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The engine: Mozilla's Bergamot (mozilla/translations' inference/, built by
// translate/build-deps.sh), one AsyncService with one worker and a small
// sentence cache. A route through English runs as Bergamot's pivot. The
// options are the ones measured on the phone (the plan's Global Constraints).

#include "engine.h"

#include "common/logging.h"
#include "translator/byte_array_util.h"
#include "translator/parser.h"
#include "translator/response.h"
#include "translator/response_options.h"
#include "translator/service.h"

#include <exception>
#include <future>
#include <iterator>
#include <map>
#include <new>
#include <sstream>

namespace translate {
namespace {

using marian::bergamot::AsyncService;
using marian::bergamot::Response;
using marian::bergamot::ResponseOptions;
using marian::bergamot::TranslationModel;

AsyncService::Config serviceConfig()
{
    AsyncService::Config config;
    config.numWorkers = 1;
    config.cacheSize = 256;
    return config;
}

std::string modelConfig(const PackFiles &files)
{
    std::ostringstream s;
    s << "models:\n  - " << files.model << "\n"
      << "vocabs:\n  - " << files.srcVocab << "\n  - " << files.trgVocab << "\n"
      << "shortlist:\n  - " << files.lex << "\n  - false\n"
      << "beam-size: 1\n"
         "normalize: 1.0\n"
         "word-penalty: 0\n"
         "max-length-break: 128\n"
         "mini-batch-words: 1024\n"
         "workspace: 128\n"
         "max-length-factor: 2.0\n"
         "skip-cost: true\n"
         "cpu-threads: 0\n"
         "quiet: true\n"
         "quiet-translation: true\n"
         "gemm-precision: int8shiftAlphaAll\n"
         "alignment: soft\n";
    return s.str();
}

} // namespace

struct Engine::Impl {
    std::map<std::string, std::shared_ptr<TranslationModel>> models;
    // After the models: its worker stops before they go.
    std::unique_ptr<AsyncService> service = std::make_unique<AsyncService>(serviceConfig());
};

Engine::Engine() : m(std::make_unique<Impl>())
{
    // Marian's ABORT throws instead of ending the process, so that a damaged
    // pack is reported rather than taking the helper down.
    marian::setThrowExceptionOnAbort(true);
}

Engine::~Engine() = default;

bool Engine::load(const Pack &pack, std::string &reason)
{
    // Every file is read here, the model's weights included, so that a
    // shortage of memory or a damaged model is reported now. Left to
    // createCompatibleModel, the weights would be checked only on the first
    // translation, in the worker thread, where a failure ends the helper.
    try {
        auto options = marian::bergamot::parseOptionsFromString(modelConfig(pack.files));
        marian::bergamot::MemoryBundle bundle = marian::bergamot::getMemoryBundleFromConfig(options);
        bool valid = bundle.models.size() == 1;
        for (const auto &model : bundle.models)
            valid = valid && model.size() > 0
                    && marian::bergamot::validateBinaryModel(model, model.size());
        if (!valid) {
            reason = "damaged";
            m->models.erase(pack.pair);
            return false;
        }
        // One replica: the service has one worker. The models outlive a
        // service (forget makes a new one), as their memory is their own.
        m->models[pack.pair] = marian::New<TranslationModel>(options, std::move(bundle), 1);
        return true;
    } catch (const std::bad_alloc &) {
        reason = "memory";
    } catch (...) {
        reason = "damaged";
    }
    m->models.erase(pack.pair);
    return false;
}

void Engine::unloadExcept(const std::vector<std::string> &keep)
{
    for (auto it = m->models.begin(); it != m->models.end();) {
        bool kept = false;
        for (const std::string &pair : keep)
            kept = kept || pair == it->first;
        it = kept ? std::next(it) : m->models.erase(it);
    }
}

bool Engine::isLoaded(const std::string &pair) const
{
    return m->models.count(pair) != 0;
}

bool Engine::translate(const std::vector<std::string> &route, const std::string &text, std::string &out,
                       std::string &reason)
{
    std::vector<std::shared_ptr<TranslationModel>> legs;
    for (const std::string &pair : route) {
        auto it = m->models.find(pair);
        if (it == m->models.end()) {
            reason = "failed";
            return false;
        }
        legs.push_back(it->second);
    }
    if (legs.empty() || legs.size() > 2) {
        reason = "failed";
        return false;
    }
    try {
        std::promise<Response> promise;
        std::future<Response> future = promise.get_future();
        auto callback = [&promise](Response &&response) { promise.set_value(std::move(response)); };
        const ResponseOptions options;
        std::string source = text;
        if (legs.size() == 1)
            m->service->translate(legs[0], std::move(source), callback, options);
        else
            m->service->pivot(legs[0], legs[1], std::move(source), callback, options);
        out = future.get().target.text;
        return true;
    } catch (const std::bad_alloc &) {
        reason = "memory";
    } catch (...) {
        reason = "failed";
    }
    return false;
}

void Engine::forget()
{
    // AsyncService::clear() only drops the queued requests; the cache has no
    // clear, so a new service (the models stay) starts with an empty one.
    // The old one goes first: each service registers Marian's loggers by
    // name, and a second registration throws.
    m->service->clear();
    m->service.reset();
    m->service = std::make_unique<AsyncService>(serviceConfig());
}

} // namespace translate
