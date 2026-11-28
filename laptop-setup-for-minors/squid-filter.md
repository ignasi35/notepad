# Filtre de dominis per al menor amb Squid

Les notes de `blabla` descriuen Squid amb usuaris autenticats i una ACL de
dominis. Aquest mètode **no és un filtre DNS**: és un proxy HTTP que pot
autoritzar connexions HTTPS segons el nom de domini. Es pot mantenir el bloqueig
per UID d'iptables perquè només permeti al menor connectar-se al proxy local.

## Abast i limitacions

- El menor només pot sortir a través del proxy `127.0.0.1:3128`; el proxy
  permet només els dominis de la seva allowlist.
- Squid filtra el nom de host, no el contingut ni els camins URL dins d'HTTPS.
  Permetre `github.com` permet l'accés a contingut allotjat sota aquest domini.
- La guia no permet SSH directe. Per treballar amb Git, utilitza URL HTTPS i
  configura Git per fer servir el proxy.
- La configuració de xarxa és temporal, igual que la regla inicial d'iptables;
  es perd en reiniciar. La persistència es pot afegir en una fase posterior.

## 1. Instal·la Squid i les eines d'autenticació

Des del compte d'administració:

```bash
sudo apt update
sudo apt install squid apache2-utils
sudo cp -a /etc/squid/squid.conf /etc/squid/squid.conf.backup
```

La configuració següent substitueix la configuració activa de Squid. La còpia
de seguretat permet restaurar-la si cal.

## 2. Crea els usuaris del proxy

Els usuaris del proxy són independents dels comptes Linux. Seguint els noms de
les notes:

```bash
sudo htpasswd -c /etc/squid/passwords alice
sudo htpasswd /etc/squid/passwords bob
sudo chown root:proxy /etc/squid/passwords
sudo chmod 640 /etc/squid/passwords
```

En aquests exemples "alice" és l'usuari adult (administrador) i "bob" és l'usuari infant.

Fes servir `-c` només quan creïs el fitxer per primer cop; altrament, sobreescriu
els usuaris existents. Canvia `alice` i `bob` pels noms que vulguis. No
comparteixis la contrasenya d'administració amb el menor.

## 3. Prepara la llista de dominis

La llista inicial és a
[`squid/allowed_domains.txt`](squid/allowed_domains.txt). Copia-la al camí de
configuració indicat a les notes:

```bash
sudo install -m 0644 squid/allowed_domains.txt /etc/squid/allowed_domains.txt
```

El fitxer conté dominis de GitHub, Copilot i VS Code com a punt de partida.
Revisa'l i adapta'l a les funcions necessàries. A Squid, escriu un domini per
línia; el prefix `.` permet els subdominis. La llista no és una garantia que
totes les funcions funcionin: consulta la [llista oficial de dominis de
Copilot](https://docs.github.com/en/copilot/reference/copilot-allowlist-reference)
i els [requisits de xarxa de VS Code](https://code.visualstudio.com/docs/setup/network).

Un cop editada, valida la llista de dominis:

```bash
sudo squid -k parse
```

En general és recomanable usar la notació `.domini.com` amb el `.` al davant per a incloure
tots els subdominis. Ves amb compte perquè afegir `domini.com` i `.domini.com` és invàlid ja 
que acceptes `.domini.com` inclou a `domini.com`.


## 4. Configura Squid

Canvia `alice` i `bob` a [`squid/squid.conf`](squid/squid.conf) pels usuaris del
pas anterior. Copia aquesta la configuració al principi del quid.conf.

```bash
sudo vi /etc/squid/squid.conf
```

Comprova la sintaxi i reinicia Squid:

```bash
sudo squid -k parse
sudo systemctl restart squid
sudo ss -ltnp | grep ':3128'
```

El listener ha de ser `127.0.0.1:3128`, no `0.0.0.0:3128` ni una adreça de xarxa.

## 5. Configura la màquina per a usar el proxy

Edita les variables d'entorn globals i configura els transports principals.

Afegeix

```
http_proxy="http://127.0.0.1:3128/"
https_proxy="http://127.0.0.1:3128/"
ftp_proxy="http://127.0.0.1:3128/"
no_proxy="localhost,127.0.0.1,::1"

HTTP_PROXY="http://127.0.0.1:3128/"
HTTPS_PROXY="http://127.0.0.1:3128/"
FTP_PROXY="http://127.0.0.1:3128/"
NO_PROXY="localhost,127.0.0.1,::1"
```

al fitxer `/etc/environment`.

## 6. Configura les aplicacions del menor

Configura VS Code perquè utilitzi `http://127.0.0.1:3128` com a proxy i
autentica't amb l'usuari restringit (`bob` a l'exemple). Configura Git per
utilitzar el mateix proxy per als repositoris HTTPS:

```bash
git config --global http.proxy http://127.0.0.1:3128
```

No desis la contrasenya d'`alice` al compte del menor. Si l'aplicació o el
navegador d'autenticació no utilitza el proxy, la connexió directa continuarà
bloquejada.
