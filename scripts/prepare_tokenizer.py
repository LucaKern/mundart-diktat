"""whisper.cpp's converter reads vocab.json and added_tokens.json.

Newer Hugging Face models only ship tokenizer.json, so write the two files from it if they are missing.
"""
import json
import sys
from pathlib import Path

folder = Path(sys.argv[1])
vocab_file = folder / "vocab.json"
added_file = folder / "added_tokens.json"

if not (vocab_file.exists() and added_file.exists()):
    tokenizer = json.loads((folder / "tokenizer.json").read_text(encoding="utf-8"))
    vocab = tokenizer["model"]["vocab"]
    added = {token["content"]: token["id"] for token in tokenizer["added_tokens"]}
    # Special tokens belong in added_tokens.json only. whisper.cpp fills them in by itself.
    first_special = min(added.values(), default=len(vocab))
    vocab = {text: number for text, number in vocab.items() if number < first_special}
    if sorted(vocab.values()) != list(range(len(vocab))):
        sys.exit("Unexpected tokenizer.json: token numbers have gaps")
    vocab_file.write_text(json.dumps(vocab, ensure_ascii=False), encoding="utf-8")
    added_file.write_text(json.dumps(added, ensure_ascii=False), encoding="utf-8")
    print("Wrote vocab.json and added_tokens.json from tokenizer.json")
