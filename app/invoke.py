"""Call Bedrock Runtime against Floci: InvokeModel and InvokeModelWithResponseStream, or Converse and
ConverseStream with --api converse, optionally through a guardrail.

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


SYSTEM = "Answer in one short sentence."


def body_format(model_id):
    """Floci picks the body format from the provider in the model id, as Bedrock does.

    An application inference profile ARN takes the format of the model it copies from; this
    demo's profile copies from an Anthropic one, so the ARN falls through to "anthropic".
    """
    provider = model_id.rsplit("/", 1)[-1].split(".")
    return "openai" if "openai" in provider[:2] else "anthropic"


def body(fmt, model_id, prompt, stream):
    if fmt == "openai":  # OpenAI Chat Completions
        return json.dumps({
            "model": model_id,
            "messages": [{"role": "system", "content": SYSTEM}, {"role": "user", "content": prompt}],
            "max_completion_tokens": 200,
            "stream": stream,
        })
    return json.dumps({  # Anthropic Messages
        "anthropic_version": "bedrock-2023-05-31",
        "max_tokens": 200,
        "system": SYSTEM,
        "messages": [{"role": "user", "content": [{"type": "text", "text": prompt}]}],
    })


def findings(assessments):
    """The policy hits in a guardrail trace's assessments, such as ['EMAIL ANONYMIZED']; misses are left out."""
    hits = []

    def walk(node):
        if isinstance(node, dict):
            if node.get("action") not in (None, "NONE") and ("name" in node or "type" in node or "match" in node):
                hits.append(f"{node.get('name') or node.get('type') or node.get('match')} {node['action']}")
            else:
                for value in node.values():
                    walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)

    walk(assessments)
    return hits


def guardrail_line(trace):
    """One line naming what the guardrail did to the input and to the answer, from a Converse or InvokeModel trace."""
    if not trace:
        return ""
    inputs = trace.get("inputAssessment", trace.get("input"))
    outputs = trace.get("outputAssessments", trace.get("outputs"))
    return f"\n  guardrail input={findings(inputs)} output={findings(outputs)}"


def invoke(c, model_id, prompt, fmt, guardrail):
    resp = c.invoke_model(modelId=model_id, body=body(fmt, model_id, prompt, False),
                          contentType="application/json", accept="application/json", **guardrail_params(guardrail))
    payload = json.loads(resp["body"].read())
    if fmt == "openai":
        text = payload["choices"][0]["message"]["content"]
    else:
        text = "".join(b.get("text", "") for b in payload.get("content", []))
    extra = ""
    if guardrail:
        extra = (f"\n  guardrailAction={payload.get('amazon-bedrock-guardrailAction')}"
                 + guardrail_line(payload.get("amazon-bedrock-trace", {}).get("guardrail")))
    print(f"[InvokeModel] {model_id}\n  -> {text}\n  usage={payload.get('usage')}{extra}")


def invoke_stream(c, model_id, prompt, fmt, guardrail):
    resp = c.invoke_model_with_response_stream(modelId=model_id, body=body(fmt, model_id, prompt, True),
                                               contentType="application/json", accept="application/json",
                                               **guardrail_params(guardrail))
    print(f"[InvokeModelWithResponseStream] {model_id}\n  -> ", end="", flush=True)
    events = []
    action, trace = None, None
    for event in resp["body"]:
        chunk = json.loads(event["chunk"]["bytes"])
        # The guardrail's action and trace come on the last chunk.
        action = chunk.get("amazon-bedrock-guardrailAction", action)
        trace = chunk.get("amazon-bedrock-trace", {}).get("guardrail", trace)
        if fmt == "openai":  # chat.completion.chunk objects with one choice
            events.append(chunk["object"])
            for choice in chunk.get("choices", []):
                print(choice["delta"].get("content", ""), end="", flush=True)
        else:
            events.append(chunk["type"])
            if chunk["type"] == "content_block_delta" and chunk["delta"].get("type") == "text_delta":
                print(chunk["delta"]["text"], end="", flush=True)
    print(f"\n  events={sorted(set(events))}")
    if guardrail:
        print(f"  guardrailAction={action}{guardrail_line(trace)}")


def converse_request(model_id, prompt, guardrail):
    request = {"modelId": model_id, "system": [{"text": SYSTEM}],
               "messages": [{"role": "user", "content": [{"text": prompt}]}],
               "inferenceConfig": {"maxTokens": 200}}
    if guardrail:
        request["guardrailConfig"] = {"guardrailIdentifier": guardrail[0], "guardrailVersion": guardrail[1],
                                      "trace": "enabled"}
    return request


def converse(c, model_id, prompt, fmt, guardrail):
    resp = c.converse(**converse_request(model_id, prompt, guardrail))
    text = "".join(b.get("text", "") for b in resp["output"]["message"]["content"])
    print(f"[Converse] {model_id}\n  -> {text}\n  stopReason={resp['stopReason']} usage={resp.get('usage')}"
          + guardrail_line(resp.get("trace", {}).get("guardrail")))


def converse_stream(c, model_id, prompt, fmt, guardrail):
    resp = c.converse_stream(**converse_request(model_id, prompt, guardrail))
    print(f"[ConverseStream] {model_id}\n  -> ", end="", flush=True)
    stop, trace = None, None
    for event in resp["stream"]:
        if "contentBlockDelta" in event:
            print(event["contentBlockDelta"]["delta"].get("text", ""), end="", flush=True)
        elif "messageStop" in event:
            stop = event["messageStop"]["stopReason"]
        elif "metadata" in event:
            trace = event["metadata"].get("trace", {}).get("guardrail")
    print(f"\n  stopReason={stop}{guardrail_line(trace)}")


def guardrail_params(guardrail):
    if not guardrail:
        return {}
    return {"guardrailIdentifier": guardrail[0], "guardrailVersion": guardrail[1], "trace": "ENABLED"}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--model-id", action="append", required=True,
                        help="model id or inference profile ARN; repeatable")
    parser.add_argument("--prompt", default="What color is a clear daytime sky?")
    parser.add_argument("--mode", choices=["invoke", "stream", "both"], default="both",
                        help="invoke: InvokeModel or Converse; stream: their streaming variant")
    parser.add_argument("--api", choices=["invoke", "converse", "all"], default="invoke",
                        help="InvokeModel and its stream, Converse and ConverseStream, or all four")
    parser.add_argument("--guardrail-id", help="apply this guardrail; Floci needs guardrails enabled")
    parser.add_argument("--guardrail-version", default="DRAFT", help="DRAFT or a published version number")
    parser.add_argument("--body-format", choices=["auto", "anthropic", "openai"], default="auto",
                        help="request body format; auto picks it from each model id")
    args = parser.parse_args()

    c = client()
    guardrail = (args.guardrail_id, args.guardrail_version) if args.guardrail_id else None
    pairs = {"invoke": [(invoke, invoke_stream)], "converse": [(converse, converse_stream)],
             "all": [(converse, converse_stream), (invoke, invoke_stream)]}[args.api]
    pick = {"invoke": slice(0, 1), "stream": slice(1, 2), "both": slice(0, 2)}[args.mode]
    fns = [fn for pair in pairs for fn in pair[pick]]
    failed = False
    for model_id in args.model_id:
        fmt = body_format(model_id) if args.body_format == "auto" else args.body_format
        for fn in fns:
            try:
                fn(c, model_id, args.prompt, fmt, guardrail)
            except Exception as exc:  # report and continue with the next call
                failed = True
                print(f"[{fn.__name__}] {model_id} FAILED: {exc}", file=sys.stderr)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
