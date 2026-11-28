# Configuració inicial: bloqueig de trànsit amb iptables

Aquesta guia parteix d'una configuració **restrictiva**: els processos que
s'executen amb l'UID del menor no poden iniciar connexions de xarxa de sortida.
No és un filtre de webs o categories: la regla bloqueja tot el trànsit de
sortida d'aquell usuari.

## 1. Instal·la Ubuntu

Descarrega Ubuntu Desktop des de [ubuntu.com/download/desktop](https://ubuntu.com/download/desktop),
prepara un USB d'instal·lació i arrenca el portàtil des d'aquest USB. Segueix
l'instal·lador i crea durant la instal·lació un compte per a l'adult responsable
amb permisos d'administració. Fes la configuració inicial i les actualitzacions
des d'aquest compte.

## 2. Crea el compte del menor

Inicia sessió amb el compte d'administració i crea un compte separat per al
menor. Des del terminal, per exemple:

```bash
sudo adduser menor
```

Canvia `menor` pel nom d'usuari que vulguis. `adduser` crea un compte estàndard;
no l'afegeixis al grup `sudo`. El menor ha d'utilitzar aquest compte, no el
compte d'administració.

## 3. Busca l'UID del menor

Des del compte d'administració, executa:

```bash
id -u menor
```

Anota el número que es mostra. En aquest exemple farem servir `1001`, però has
d'utilitzar l'UID real del compte que acabes de crear.

## 4. Afegeix la regla d'iptables

Substitueix `1001` per l'UID obtingut al pas anterior i executa:

```bash
sudo iptables -A OUTPUT -m owner --uid-owner 1001 -j DROP
```

La regla afegeix al final de la cadena `OUTPUT` una regla que descarta els
paquets de sortida generats per processos amb aquell UID. Amb la configuració
inicial habitual —política `OUTPUT` a `ACCEPT` i sense regles anteriors que
permetin el trànsit— l'usuari adult conserva la connexió i el menor no pot
accedir a la xarxa.

Comprova la regla amb:

```bash
sudo iptables --list-rules
```

Hauries de veure una línia semblant a:

```text
-A OUTPUT -m owner --uid-owner 1001 -j DROP
```

Per validar el resultat, inicia sessió amb el compte del menor i comprova que
no pot connectar-se a la xarxa.

Per permetre una llista concreta de dominis al menor a través d'un proxy local,
consulta [Filtre de dominis amb Squid](squid-filter.md).

## Abast i limitacions

- La regla bloqueja **tot** el trànsit de sortida del menor, inclosos DNS,
  navegació, aplicacions i connexions a la xarxa local. No bloqueja només
  Internet ni selecciona webs concretes.
- La regla s'aplica als paquets associats a l'UID indicat; no s'aplica als
  processos executats amb altres UID.
- `iptables` gestiona IPv4. Si el sistema té IPv6 actiu, aquesta regla per si
  sola no bloqueja el trànsit IPv6.
- La regla afegida amb aquesta ordre és temporal i normalment es perd en
  reiniciar el portàtil. La persistència es documentarà en una guia separada.
- Si ja hi ha regles anteriors a `OUTPUT` que accepten trànsit, poden tenir
  efecte abans d'aquesta regla. Revisa la llista completa abans d'aplicar-la.
