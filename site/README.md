# site/ — web estática de Yield Lean

Sitio estático sin dependencias ni conexión a wallet (solo HTML/CSS/JS). Se sirve tal cual
desde GitHub Pages (rama `main`, carpeta `/site`) o cualquier hosting estático; para un dominio
propio (p. ej. `leanfarm.xyz`) basta un archivo `CNAME` con el dominio y el registro DNS.

## Archivos

* `index.html` — contenido en español; cada texto traducible lleva `data-en="..."`.
* `styles.css` — tema oscuro, responsive, sin fuentes externas.
* `config.js` — direcciones, hashes, fechas y enlaces (único lugar a editar cuando cambien).
* `app.js` — rellena direcciones/enlaces, botones de copiar, contador de fases (notice → open →
  closed → refund) y conmutador ES/EN (guarda preferencia en `localStorage`).

## Estado de los datos

Los datos on-chain son los del 2026-12-17 (anuncio del Fair Launch). El contador y la fase se
calculan con el reloj del navegador a partir de `opens` (2026-12-21T16:00:00Z), `closes`
(2026-12-28T16:00:00Z) y `refunds` (2026-12-30T16:00:00Z). No hay backend ni llamadas RPC.

## Actualizar antes de anunciar la apertura

1. Re-ejecutar `review_fair_launch` y `check_presale` el 2026-12-20/21 (ver `FAIR_LAUNCH.md`).
2. Si cambia algo, editar `config.js` (p. ej. `bounties` ya resueltos) y volver a desplegar.
3. Tras el `Finalize` (2026-12-28), añadir el pool, el NFT de posición y la primera granja en la
   sección 04; mientras no exista granja abierta, el texto debe seguir diciendo «lista, esperando
   fondos» y no prometer rendimiento.

## Probar en local

```sh
cd site
python3 -m http.server 8765
# http://127.0.0.1:8765/
```

## Desplegar

```sh
gh api -X POST repos/Aethel369/solana-yield-farm-lean/pages \
  -f 'source[branch]=main' -f 'source[path]=/site'
# URL: https://aethel369.github.io/solana-yield-farm-lean/
```
