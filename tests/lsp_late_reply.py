"""Fake language server for test_lsp_reply.vim: answers every request with a
notification first and the response 50 ms later."""
import json
import sys
import time


def send(msg):
    body = json.dumps(msg)
    sys.stdout.write('Content-Length: %d\r\n\r\n%s' % (len(body), body))
    sys.stdout.flush()


while True:
    size = 0
    while True:
        line = sys.stdin.readline()
        if not line:
            sys.exit()
        if line in ('\r\n', '\n'):
            break
        if line.lower().startswith('content-length'):
            size = int(line.split(':')[1])
    request = json.loads(sys.stdin.read(size))
    send({'jsonrpc': '2.0', 'method': 'note', 'params': {}})
    time.sleep(0.05)
    send({'jsonrpc': '2.0', 'id': request['id'], 'result': 'ok'})
