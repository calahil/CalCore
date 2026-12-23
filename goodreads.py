import random
import re
import time
import requests
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry
from bs4 import BeautifulSoup

BASE_URL = "https://www.goodreads.com/author/quotes/58.Frank_Herbert"
OUTPUT_FILE = "quotes.lua"
MAX_CHARS = 215

# Allow standard ASCII plus common English typographic punctuation
ALLOWED_NON_ASCII = set("“”‘’—―…")

session = requests.Session()
session.headers.update({
    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:132.0) Gecko/20100101 Firefox/132.0",
    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
    "Accept-Language": "en-US,en;q=0.5",
})

retries = Retry(
    total=5,
    backoff_factor=3,
    status_forcelist=[429, 500, 502, 503, 504],
    allowed_methods=["GET"],
)
session.mount("https://", HTTPAdapter(max_retries=retries))

def is_clean_english_charset(text):
    return all(ord(c) <= 127 or c in ALLOWED_NON_ASCII for c in text)

def format_quote(div):
    # Strip Goodreads' book/author metadata span and scripts completely
    for tag in div.find_all(["span", "script"]):
        tag.decompose()

    # Preserve internal line breaks inside the quote
    for br in div.find_all("br"):
        br.replace_with("\n")

    raw = div.get_text()
    # Remove Goodreads' trailing attribution dash at the very end of the div
    raw = re.sub(r"\s*[―—]\s*$", "", raw).strip()

    # Collapse spaces/tabs and normalize outer quotes
    raw = re.sub(r"[ \t]+", " ", raw)
    raw = re.sub(r"\n+", "\n", raw).strip('“”"')

    if not raw or not is_clean_english_charset(raw):
        return None

    # Split on an em-dash (— \u2014 or ― \u2015) embedded inside the quote itself
    parts = re.split(r"\s*([—―])\s*", raw, maxsplit=1)

    if len(parts) == 3:
        quote_part = parts[0].strip().strip('“”"')
        dash = parts[1]
        embedded_attr = parts[2].strip().strip('“”"')
        formatted = f'"{quote_part}"\n{dash} {embedded_attr}'
    else:
        formatted = f'"{raw}"'

    if len(formatted) > MAX_CHARS:
        return None

    return formatted

def write_packed_lua(quotes_list):
    delimiter = "\0"
    blob = delimiter.join(quotes_list)

    offsets = []
    cursor = 1
    delim_bytes = len(delimiter.encode("utf-8"))

    for q in quotes_list:
        byte_len = len(q.encode("utf-8"))
        start_idx = cursor
        end_idx = cursor + byte_len - 1
        offsets.append(f"{start_idx},{end_idx}")
        cursor = end_idx + 1 + delim_bytes

    escaped_blob = (
        blob.replace("\\", "\\\\")
            .replace('"', '\\"')
            .replace("\r", "\\r")
            .replace("\n", "\\n")
            .replace("\0", "\\000")
    )

    with open(OUTPUT_FILE, "w", encoding="utf-8") as f:
        f.write("local CC, L, _, _, _ = unpack(select(2, ...))\n\n")
        f.write(f'CC.QuoteBlob = "{escaped_blob}"\n')
        f.write("CC.QuoteOffsets = {\n")
        for i in range(0, len(offsets), 10):
            f.write("    " + ", ".join(offsets[i:i + 10]) + ",\n")
        f.write("}\n")

quotes = []
page = 1

while True:
    print(f"Fetching page {page}...")
    try:
        resp = session.get(f"{BASE_URL}?page={page}", timeout=(10, 30))
        resp.raise_for_status()
    except requests.exceptions.RequestException as e:
        print(f"Failed on page {page}: {e}")
        print("Saving progress collected so far...")
        break

    soup = BeautifulSoup(resp.text, "html.parser")
    quote_divs = soup.find_all("div", class_="quoteText")

    if not quote_divs:
        print("No more quotes found.")
        break

    for div in quote_divs:
        formatted = format_quote(div)
        if formatted:
            quotes.append(formatted)

    write_packed_lua(quotes)

    next_link = soup.find("a", class_="next_page")
    if not next_link:
        break

    page += 1
    time.sleep(random.uniform(2.5, 4.5))

print(f"Done. Packed {len(quotes)} quotes (<= {MAX_CHARS} chars) into {OUTPUT_FILE}.")
