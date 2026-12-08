"""Resolve model identifiers to the provider used by translation workers."""
import os
DOCKER_MODELS = {
    "mimo-v2.6:9b": "ai/mimo-v2.6:9b",
    "qwen3.5:9b": "ai/qwen3.5:9b",
    "qwen3.5:4b": "ai/qwen3.5:4b",
    "gemma4:e4b": "ai/gemma4:e4b",
    "qwen3-coder:30b": "ai/qwen3-coder:30B",
    "deepcoder:14b-preview-q4_K_M": "ai/deepcoder-preview:14B-Q4_K_M",
    "gemma4:12b": "ai/gemma4:12b",
    "ministral-3:14b": "ai/ministral3:14B",
    "deepseek-r1:8b": "ai/deepseek-r1-distill-llama:8B-Q4_K_M",
    "ministral-3:8b": "ai/ministral3:8B",
    "qwen3:8b": "ai/qwen3:8b",
    "embeddinggemma-2:270m": "ai/embeddinggemma-2",
}


def resolve_model(model, openrouter_key, environ=None):
    """Return (URL, provider model, credential, provider) without logging secrets."""
    env = os.environ if environ is None else environ
    if model.startswith("openai/") or model in ("gpt-6.1-terra", "gpt-5.6-terra"):
        name = model[len("openai/"):] if model.startswith("openai/") else model
        return ("https://api.openai.com/v1/chat/completions", name,
                env.get("OPENAI_API_KEY", "").strip(), "openai")
    if model.startswith("ollama/") or model.startswith("ai/"):
        docker = env.get("ABSTRACTIONS_LOCAL_PROVIDER", "ollama") == "docker"
        default = ("http://model-runner.docker.internal/engines/v1" if docker
                   else "http://127.0.0.1:11434/v1")
        base = env.get("ABSTRACTIONS_LOCAL_API_BASE", default).rstrip("/")
        name = model[len("ollama/"):] if model.startswith("ollama/") else model
        if docker and model.startswith("ollama/"):
            name = DOCKER_MODELS.get(name, name)
        return (base + "/chat/completions", name,
                env.get("OLLAMA_API_KEY", "").strip(), "docker" if docker else "ollama")
    # OpenRouter's virtual routing model itself is named "openrouter/auto".
    name = (model if model in ("openrouter/auto", "openrouter/auto-code") else
            model[len("openrouter/"):] if model.startswith("openrouter/") else model)
    return ("https://openrouter.ai/api/v1/chat/completions", name,
            openrouter_key.strip(), "openrouter")
