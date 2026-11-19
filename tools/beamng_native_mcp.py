"""Client for BeamNG 0.40's bundled, loopback MCP server (no BeamNGpy needed)."""
import argparse
import json
import urllib.request

URL = 'http://127.0.0.1:29292/mcp'


def rpc(method, params=None, timeout=20):
    request = urllib.request.Request(URL, data=json.dumps({
        'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params or {}
    }).encode(), headers={'Content-Type': 'application/json', 'Accept': 'application/json, text/event-stream'})
    with urllib.request.urlopen(request, timeout=timeout) as response:
        result = json.load(response)
    if 'error' in result:
        raise RuntimeError(result['error'])
    return result['result']


def call(name, arguments=None):
    result = rpc('tools/call', {'name': name, 'arguments': arguments or {}})
    if result.get('isError'):
        raise RuntimeError(result)
    text = '\n'.join(c['text'] for c in result.get('content', []) if c['type'] == 'text')
    try:
        return json.loads(text)
    except json.JSONDecodeError:
        return text


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('name')
    parser.add_argument('--arguments', default='{}')
    parser.add_argument('--lua-file')
    args = parser.parse_args()
    arguments = json.loads(args.arguments)
    if args.lua_file:
        from pathlib import Path
        arguments['code'] = Path(args.lua_file).read_text(encoding='utf-8')
    print(json.dumps(call(args.name, arguments), indent=2))
