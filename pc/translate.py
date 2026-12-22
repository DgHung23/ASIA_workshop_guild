"""Vietnamese -> English translation.

Every backend is a function  translate(text, source, target) -> str.
To add another one (for example a local AI model), write the function and add it to BACKENDS.
"""

import os

import requests

MYMEMORY_URL = "https://api.mymemory.translated.net/get"


def mymemory(text: str, source: str = "vi", target: str = "en") -> str:
    """Free online service, no account. Limit: 500 bytes of UTF-8 per request.

    Set the environment variable MYMEMORY_EMAIL to raise the daily limit from 5,000 to 50,000 characters.
    """
    if not text or not text.strip():
        raise ValueError("Text cannot be empty")
    if len(text.encode("utf-8")) > 500:
        raise ValueError("Text is longer than 500 bytes")
    params = {"q": text, "langpair": f"{source}|{target}"}
    email = os.environ.get("MYMEMORY_EMAIL", "").strip()
    if email:
        params["de"] = email
    response = requests.get(MYMEMORY_URL, params=params, timeout=30)
    response.raise_for_status()
    result = response.json()
    if str(result.get("responseStatus")) != "200":
        raise RuntimeError(result.get("responseDetails") or f"MyMemory error: {result}")
    return str(result["responseData"]["translatedText"])


BACKENDS = {"mymemory": mymemory}
