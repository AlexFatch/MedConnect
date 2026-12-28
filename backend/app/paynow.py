import hashlib, hmac
from urllib.parse import parse_qsl
import requests

START_URL = "https://www.paynow.co.zw/interface/remotetransaction"

class PaynowError(Exception):
    pass

def sign(values, key):
    """values: (name, value) pairs in message order."""
    text = "".join(str(v) for k, v in values if k.lower() != "hash") + key
    return hashlib.sha512(text.encode()).hexdigest().upper()

def parse(body, key):
    """Decode a Paynow message and reject it unless the hash matches."""
    pairs = parse_qsl(body, keep_blank_values=True)
    data = {k.lower(): v for k, v in pairs}
    if data.get("status", "").lower() == "error":  # error replies carry no hash
        raise PaynowError(data.get("error", "Paynow error"))
    if not hmac.compare_digest(data.get("hash", "").encode(), sign(pairs, key).encode()):
        raise PaynowError("bad hash")
    return data

def post(url, data=None):
    try:
        r = requests.post(url, data=data, timeout=20)
        r.raise_for_status()
    except requests.RequestException as e:
        raise PaynowError("cannot reach Paynow") from e
    return r.text

def start(cfg, reference, amount, phone, email):
    url = cfg.get("PAYNOW_RESULT_URL") or "http://localhost:5000/api/v1/payments/paynow/result"
    values = [("id", cfg["PAYNOW_INTEGRATION_ID"]), ("reference", reference),
              ("amount", f"{amount:.2f}"), ("additionalinfo", "MedConnect"),
              ("returnurl", url), ("resulturl", url), ("authemail", email),
              ("phone", phone), ("method", "ecocash"), ("status", "Message")]
    key = cfg["PAYNOW_INTEGRATION_KEY"]
    return parse(post(START_URL, values + [("hash", sign(values, key))]), key)

def poll(cfg, poll_url):
    return parse(post(poll_url), cfg["PAYNOW_INTEGRATION_KEY"])
