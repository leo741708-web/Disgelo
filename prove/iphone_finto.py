"""iPhone finto per le prove: usbmuxd, lockdown e SSH. Uso: iphone_finto.py <socket> <radice file> <udid> <ecid> <modello> <porta ssh dell'iPhone, 0=nessuna>"""
import sys,os,socket,struct,plistlib,threading,subprocess,paramiko
sk,radice,udid,ecid,modello,pssh=sys.argv[1:7]; ecid=int(ecid); pssh=int(pssh)
chiave=paramiko.RSAKey.generate(2048)
def rx(c,n):
    b=b''
    while len(b)<n:
        x=c.recv(n-len(b))
        if not x: raise EOFError
        b+=x
    return b
def lockdown(c):
    V={"UniqueChipID":ecid,"ProductType":modello,"ProductVersion":"12.5.8","UniqueDeviceID":udid}
    while True:
        q=plistlib.loads(rx(c,struct.unpack('>I',rx(c,4))[0])); k=q.get("Key")
        r={"Request":"GetValue"}
        if k is None: r["Value"]=V
        elif k=="ActivationState": r["Value"]="Activated"
        elif k in V: r["Value"]=V[k]
        else: r["Error"]="MissingValue"
        d=plistlib.dumps(r); c.sendall(struct.pack('>I',len(d))+d)
class S(paramiko.ServerInterface):
    def check_auth_password(s,u,p): return paramiko.AUTH_SUCCESSFUL if (u,p)==("root","alpine' $x") else paramiko.AUTH_FAILED
    def get_allowed_auths(s,u): return "password"
    def check_channel_request(s,k,i): return paramiko.OPEN_SUCCEEDED
    def check_channel_exec_request(s,ch,cmd):
        def f():
            import time; time.sleep(0.2)  # prima deve partire la conferma del comando
            p=subprocess.run(["/bin/sh","-c",cmd.decode().replace("/private/var",radice)],capture_output=True)
            ch.sendall(p.stdout); ch.sendall_stderr(p.stderr); ch.send_exit_status(p.returncode); ch.close()
        threading.Thread(target=f,daemon=True).start(); return True
def ssh(c):
    t=paramiko.Transport(c); t.add_server_key(chiave)
    # Come un iPhone vecchio: solo chiave ssh-rsa e scambio di chiavi SHA-1.
    o=t.get_security_options(); o.key_types=("ssh-rsa",); o.kex=("diffie-hellman-group14-sha1",)
    t.start_server(server=S())
    ch=t.accept(20)  # va tenuto: se il canale viene liberato, paramiko lo chiude
    t.join()
def servi(c):
    try:
        while True:
            n,v,ty,tag=struct.unpack('<4I',rx(c,16)); m=plistlib.loads(rx(c,n-16)); k=m["MessageType"]; vai=None
            if k=="ListDevices": r={"DeviceList":[{"DeviceID":7,"MessageType":"Attached","Properties":{"SerialNumber":udid,"ConnectionType":"USB"}}]}
            else:
                porta=socket.ntohs(m["PortNumber"]); vai={62078:lockdown,**({pssh:ssh} if pssh else {})}.get(porta) if m["DeviceID"]==7 else None
                r={"MessageType":"Result","Number":0 if vai else 3}
            d=plistlib.dumps(r); c.sendall(struct.pack('<4I',len(d)+16,1,8,tag)+d)
            if vai: return vai(c)
    except EOFError: pass
s=socket.socket(socket.AF_UNIX); s.bind(sk); s.listen(16)
while True: threading.Thread(target=servi,args=(s.accept()[0],),daemon=True).start()
