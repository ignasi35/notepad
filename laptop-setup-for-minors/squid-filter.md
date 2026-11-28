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

## 4. Configura Squid

Canvia `alice` i `bob` a [`squid/squid.conf`](squid/squid.conf) pels usuaris del
pas anterior. Des del directori arrel del repositori, instal·la aquesta
configuració:

```bash
sudo install -m 0644 laptop-setup-for-minors/squid/squid.conf /etc/squid/squid.conf
```

La configuració és completa: substitueix la configuració per defecte, fixa el
listener a loopback i no inclou la regla per defecte `http_access allow
localhost`, que podria saltar-se l'allowlist.

Comprova la sintaxi i reinicia Squid:

```bash
sudo squid -k parse
sudo systemctl restart squid
sudo ss -ltnp | grep ':3128'
```

El listener ha de ser `127.0.0.1:3128`, no `0.0.0.0:3128` ni una adreça de xarxa.

## 5. Limita la sortida del compte Linux del menor

El script [scripts/minor-squid-egress.sh](scripts/minor-squid-egress.sh) crea
una cadena d'iptables per a l'UID del menor:

```bash
sudo bash scripts/minor-squid-egress.sh apply NOMBRE_LINUX_DEL_MENOR
```

La cadena permet només TCP cap al proxy local per IPv4 i descarta la resta de
trànsit de sortida del menor. També bloqueja tota la sortida IPv6 per a aquest
UID, que la regla inicial basada només en `iptables` no cobria. No obre ports
entrants. El proxy ha d'estar en funcionament abans d'aplicar el script.

Per tornar al bloqueig total de sortida:

```bash
sudo bash scripts/minor-squid-egress.sh remove NOMBRE_LINUX_DEL_MENOR
```

En eliminar l'excepció, el script conserva una regla `DROP` per al menor a IPv4
i IPv6. Les regles no persisteixen després de reiniciar.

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

## Sobre les notes noves de `blabla`

Les noves línies de les notes **no formen part del procediment anterior**, per
motius diferents:

- La regla `nat OUTPUT` proposada redirigeix només TCP/80 cap al port 3129, però
  la configuració d'aquesta guia és un proxy explícit al port 3128. El script
  permet només aquest port local. A més, `! --uid-owner proxy` vol dir «qualsevol
  UID excepte el del procés proxy», no «només l'UID del menor». Per tant, no
  afegeixis aquesta regla: no és equivalent al filtratge per UID de la guia i
  no cobreix HTTPS/TCP 443.
- Les variables afegides a `/etc/environment` són globals i afectarien també
  el compte de l'adult. Per mantenir-ho només per al menor, configura el proxy
  al perfil de VS Code i a Git del seu compte, com al pas anterior; no posis
  aquestes variables a `/etc/environment`. `ftp_proxy` tampoc és necessari
  per a aquesta configuració.
- La regla `http_access allow authenticated_users` de les notes permetria
  accés sense allowlist a qualsevol altre usuari autenticat que no sigui
  `alice` o `bob`. La configuració de la guia acaba amb `http_access deny all`
  perquè només `alice` tingui accés general i els altres usuaris quedin
  limitats a `allowed_domains.txt`.

## Notes sobre la política

- L'usuari `alice` té accés sense allowlist **només quan utilitza Squid**; el
  tallafoc per UID s'aplica al compte Linux del menor, no al de l'adult.
- L'autenticació Basic no xifra la contrasenya entre client i proxy. Aquí el
  listener només és accessible des del mateix portàtil (`127.0.0.1`); no
  canviïs el listener perquè escolti a la xarxa local sense afegir TLS i
  controls d'accés.
- Si una funció no funciona, afegeix només el domini que falti després de
  comprovar els registres de Squid i la documentació oficial. No substitueixis
  l'allowlist per una regla que permeti qualsevol TCP 443.
