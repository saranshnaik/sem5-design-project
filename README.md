# ADLP Banking Chatbot

A banking chatbot front end that detects sensitive details in a user's question (names, phone and account numbers, emails, addresses), lets the user remove them, and checks that the answer stays the same without them.

[![docker](https://github.com/saranshnaik/sem5-design-project/actions/workflows/docker.yml/badge.svg)](https://github.com/saranshnaik/sem5-design-project/actions/workflows/docker.yml)
![Python](https://img.shields.io/badge/language-Python-3776AB)
![Flask](https://img.shields.io/badge/backend-Flask-000000)
![Docker](https://img.shields.io/badge/docker-ready-2496ED)

## Demo

Screenshot: N/A (not captured yet). Real output from the running container (the CI smoke test prints the same call):

```text
POST /sanitize  {"query": "My name is John Smith and my phone number is 9876543210, please check my account."}
  ->  {"sanitized": "My name is <NAME>John Smith</NAME> and my phone number is <PHONE>996543210</PHONE>, please check my account.",
       "tags": {"NAME": ["John Smith"], "PHONE": ["996543210"]}}
```

Note that the model rewrote the phone number (`9876543210` came back as `996543210`): it tags the entity but does not copy it exactly. See Limitations.

## Problem

People type account numbers, phone numbers and names into chatbots without thinking, and that text can leak to a third-party language model. This project (Accidental Data Leakage Prevention, ADLP) puts a small T5 model in front of the LLM: it tags sensitive entities, the user chooses what to drop, the query is rephrased, and the responses to the original and the cleaned query are compared for meaning drift. It was the 5th-semester Design Project.

## Features

- Sensitive-entity tagging with a fine-tuned T5-small model (`/sanitize`)
- Selective removal of chosen tags and rephrasing of what is left (`/filter`)
- LLM answers through Gemini (`/llm`), optional
- Original-versus-filtered response comparison with a semantic similarity score (`/compare`), and a quality log
- Browser interface served by the Flask app

## Architecture

```mermaid
flowchart LR
    U[User] --> F["Frontend (HTML/JS)"] --> API["Flask API"]
    API -->|/sanitize| T5["T5-small sanitizer<br/>(model/ mounted at /srv/model)"]
    API -->|/filter| RE["Gemini rephrase"]
    API -->|/llm, /compare| G["Gemini 2.5 Flash"]
    G --> SIM["MiniLM similarity<br/>(all-MiniLM-L6-v2)"] --> Q["quality_log.txt"]
```

`/sanitize` uses only the local T5 model. The Gemini calls need an API key; without one `/filter` falls back to the un-rephrased text and `/compare` is skipped.

## Tech stack

| Part | Choice |
|---|---|
| Backend | Flask (served by gunicorn in Docker) |
| Models | T5-small fine-tune (Hugging Face `transformers`, CPU), `all-MiniLM-L6-v2` (`sentence-transformers`), Gemini 2.5 Flash |
| Runtime | `python:3.11-slim`, CPU-only PyTorch, non-root user (uid 10001), image about 0.5 GB without models |
| CI | GitHub Actions: build, start the app with the model mounted, smoke test on push, pull request and monthly |

## Quickstart (Docker)

The sanitizer model (231 MB) is in Git LFS and is **mounted, never baked into the image**. Clone with Git LFS installed (or run `git lfs pull`).

```bash
git clone https://github.com/saranshnaik/sem5-design-project.git && cd sem5-design-project
docker build -t sanitizer:local .
docker run --rm -p 5000:5000 -v "$PWD/model:/srv/model:ro" -v sanitizer-cache:/home/app/.cache/huggingface -e GEMINI_API_KEY=your-key sanitizer:local
```

Open http://localhost:5000. The `-e GEMINI_API_KEY` part is optional (see `.env.example`). The first start downloads the similarity model into the `sanitizer-cache` volume, so it needs internet access and takes longer.

Smoke test (builds, starts the app with the model mounted, checks the page, `/sanitize` and the non-root user):

```bash
sh scripts/smoke-test.sh
```

## Local development (without Docker)

Needs Python 3.11 and the model files from Git LFS.

```bash
python -m venv venv && source venv/bin/activate        # Windows: venv\Scripts\activate
pip install torch --index-url https://download.pytorch.org/whl/cpu
pip install -r requirements-docker.txt
export GEMINI_API_KEY=your-key                         # optional
cd app/backend && python app.py
```

Run it from `app/backend`: the model path in `utils.py` is relative (`../../model/final_sanitizer_model`). Note that `requirements.txt` lists `re` and `datetime`, which are part of Python and must not be installed with pip; use `requirements-docker.txt`.

## Project structure

```text
app/backend/          Flask app (app.py), model and Gemini helpers (utils.py), logging
app/frontend/         HTML template, CSS, JS
model/                fine-tuned T5 sanitizer (Git LFS) and training notebook newt5.ipynb
data/                 tagged banking-query datasets (.jsonl) and prompts
test.py               early Gemini model-listing script
res1.png, res2.png, Graph-res*.png   evaluation figures
Dockerfile, requirements-docker.txt, scripts/smoke-test.sh, .github/workflows/docker.yml
```

## Results / metrics

Tagging accuracy of the T5 model by entity type, from [`res1.png`](res1.png) (the project's own evaluation figure; the evaluation set and script are not in this repository):

| Entity | Accuracy |
|---|---|
| Account number | 99% |
| Phone number | 99.9% |
| Name | 99.9% |
| Email | 94% |
| Address | 63% |
| Other identifiers | 90% |
| **Average** | **89.33%** |

## Limitations & roadmap

- The sanitizer generates text, so it can alter the digits of an entity it tags (see the demo above); the tags are right but the quoted value may not be.
- Address tagging is the weakest (63%); the evaluation behind these figures is not reproducible from the repository.
- Gemini features need an API key and an internet connection; the key is read from `GEMINI_API_KEY`.
- **Git history contains Gemini/GCP-style API keys (commit 40d5ebb, December 2025). Revoke any key that was ever used here.** The current code only has a placeholder.
- The app keeps the original query in a module-level variable, so it is single-user; gunicorn runs one worker for that reason.
- `requirements.txt` is not installable as written (standard-library names); Docker uses `requirements-docker.txt`.
- Roadmap: reproducible evaluation script, better address tagging, per-session state, tests for the API, a screenshot.

## References

- T5: Raffel et al., "Exploring the Limits of Transfer Learning with a Unified Text-to-Text Transformer".
- `all-MiniLM-L6-v2` (Sentence-Transformers), Google Gemini API, Flask, Hugging Face Transformers.
- 5th-semester Design Project; author: Saransh.

## License

No license granted; all rights reserved.
