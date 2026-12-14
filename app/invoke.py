"""Call Bedrock Runtime InvokeModel and InvokeModelWithResponseStream against Floci.

The only Floci-specific setting is endpoint_url. Credentials are dummies: Floci does not check them.
"""

import argparse
import json
import os
import sys

import boto3
from botocore.config import Config

ENDPOINT = os.environ.get("FLOCI_ENDPOINT", "http://localhost:4566")
REGION = os.environ.get("AWS_REGION", "us-east-1")


def client():
    return boto3.client(
        "bedrock-runtime",
        endpoint_url=ENDPOINT,
        region_name=REGION,
        aws_access_key_id="test",
        aws_secret_access_key="test",
        # total_max_attempts=1: each retry would spend subscription quota again.
        config=Config(read_timeout=330, retries={"total_max_attempts": 1}),
    )


def body(prompt):
    return json.dumps({
        "anthropic_version": "bedrock-2023-05-31",
        "max_tokens": 200,
        "system": "Answer in one short sentence.",
        "messages": [{"role": "user", "content": [{"type": "text", "text": prompt}]}],
    })


def invoke(c, model_id, prompt):
    resp = c.invoke_model(modelId=model_id, body=body(prompt),
                          contentType="application/json", accept="application/json")
    payload = json.loads(resp["body"].read())
    text = "".join(b.get("text", "") for b in payload.get("content", []))
    print(f"[InvokeModel] {model_id}\n  -> {text}\n  usage={payload.get('usage')}")


def invoke_stream(c, model_id, prompt):
    resp = c.invoke_model_with_response_stream(modelId=model_id, body=body(prompt),
                                               contentType="application/json", accept="application/json")
    print(f"[InvokeModelWithResponseStream] {model_id}\n  -> ", end="", flush=True)
    events = []
    for event in resp["body"]:
        chunk = json.loads(event["chunk"]["bytes"])
        events.append(chunk["type"])
        if chunk["type"] == "content_block_delta" and chunk["delta"].get("type") == "text_delta":
            print(chunk["delta"]["text"], end="", flush=True)
    print(f"\n  events={sorted(set(events))}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--model-id", action="append", required=True,
                        help="model id or inference profile ARN; repeatable")
    parser.add_argument("--prompt", default="What color is a clear daytime sky?")
    parser.add_argument("--mode", choices=["invoke", "stream", "both"], default="both")
    args = parser.parse_args()

    c = client()
    failed = False
    for model_id in args.model_id:
        for fn in ([invoke] if args.mode == "invoke" else [invoke_stream] if args.mode == "stream"
                   else [invoke, invoke_stream]):
            try:
                fn(c, model_id, args.prompt)
            except Exception as exc:  # report and continue with the next call
                failed = True
                print(f"[{fn.__name__}] {model_id} FAILED: {exc}", file=sys.stderr)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
