"""Exercise real services through NGINX; never substitute mocks for this check."""
import urllib.request, urllib.parse, urllib.error, http.cookiejar, json, uuid, os
import time
from datetime import datetime, timezone

base=os.environ.get('YMB_BASE_URL', 'http://localhost').rstrip('/')
jar=http.cookiejar.CookieJar()
client=urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar))
def request(path,data=None):
    payload=urllib.parse.urlencode(data).encode() if data is not None else None
    return client.open(base+path,payload,timeout=20)
assert b'Yarrow-Mullein Bank Services' in request('/').read()
try:
    request('/api/transactions')
    raise AssertionError('Transactions must require login')
except urllib.error.HTTPError as exc:
    assert exc.code==401
email='ci-'+uuid.uuid4().hex+'@example.test'
credentials={'email':email,'password':uuid.uuid4().hex}
registration=dict(credentials,first_name='CI',last_name='Test')
assert b'Registration successful' in request('/api/register',registration).read()
assert b'Dashboard' in request('/api/login',credentials).read()
assert b'Deposit successful' in request('/api/deposit',{'amount':'600.45'}).read()
assert b'Withdrawal successful' in request('/api/withdraw',{'amount':'100.20'}).read()
assert b'$500.25' in request('/api/dashboard').read()
deadline = time.monotonic() + 30
while True:
    try:
        with request('/api/transactions') as response:
            assert response.headers.get('X-YMB-Service') == 'transactions'
            groups = json.load(response)
        if sum(len(group['transactions']) for group in groups) == 2:
            break
    except urllib.error.HTTPError as error:
        if error.code != 404:
            raise
    if time.monotonic() >= deadline:
        raise AssertionError('The reporting database did not receive both transactions')
    time.sleep(1)
request('/api/logout').read()
try:
    request('/api/transactions')
    raise AssertionError('Logout must remove access')
except urllib.error.HTTPError as exc:
    assert exc.code==401
print(json.dumps({'status':'passed','timestamp_utc':datetime.now(timezone.utc).isoformat(),'checks':['portfolio','registration','login','decimal deposit','decimal withdrawal','balance 500.25','authenticated JavaScript report','logout']},indent=2))
