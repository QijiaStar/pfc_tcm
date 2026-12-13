"""通过 PLECS XML-RPC 服务器运行仿真（无 GUI）。

前置条件：PLECS_server.exe -e 已在后台运行（监听 localhost:1080）。
用法：
    python run_plecs.py [stop_time]     # stop_time 省略则用模型里的 TimeSpan
"""
import os
import sys
import time
import xmlrpc.client

HOST = "http://localhost:1080/RPC2"
MODEL_PATH = r"D:\wangz\WorkSpace\pfc_tcm\06_Sim_model\PFC_LLC_OpenLoop"
MODEL_NAME = os.path.basename(MODEL_PATH)      # simulate/close 只认模型名，不认全路径

server = xmlrpc.client.ServerProxy(HOST, allow_none=True)

t0 = time.time()
server.plecs.load(MODEL_PATH)
print(f"loaded in {time.time() - t0:.1f}s")

opts = {}
if len(sys.argv) > 1 and sys.argv[1] not in ("", "0"):
    opts["SolverOpts"] = {"StopTime": float(sys.argv[1])}

t0 = time.time()
try:
    res = server.plecs.simulate(MODEL_NAME, [opts] if opts else [])
    print(f"simulated in {time.time() - t0:.1f}s -> {res!r}")
except xmlrpc.client.Fault as e:
    print("FAULT:", e.faultString)
    raise

try:
    server.plecs.close(MODEL_NAME)
except Exception:
    pass
print("done")
