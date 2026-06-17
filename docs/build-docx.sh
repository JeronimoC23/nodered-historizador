#!/usr/bin/env bash
# Genera el .docx del documento descriptivo a partir del Markdown.
#  - quita el bloque ```mermaid``` (se usa la captura de la arquitectura)
#  - convierte con pandoc (imagenes embebidas)
#  - autoajusta las tablas al contenido
# Uso:  bash build-docx.sh
set -euo pipefail
cd "$(dirname "$0")"   # carpeta docs/

SRC="pulso-i4.0-descripcion-producto.md"
OUT="../Pulso i4.0 - Documentacion.docx"

python3 - "$SRC" <<'PY'
import re, sys
src=open(sys.argv[1],encoding='utf-8').read()
out=re.sub(r"```mermaid.*?```\n\n?", "", src, flags=re.DOTALL)
open('.build-pulso.md','w',encoding='utf-8').write(out)
PY

pandoc ".build-pulso.md" -o "$OUT" --resource-path=.

python3 - "$OUT" <<'PY'
import sys
from docx import Document
from docx.shared import Inches
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
docx = sys.argv[1]
doc=Document(docx)
CONTENT_W=9360   # twips ~ 6.5"
def setw(el,w):
    el.set(qn('w:w'),str(w)); el.set(qn('w:type'),'dxa')
for t in doc.tables:                           # anchos proporcionales al contenido (layout fijo)
    tbl=t._tbl
    ncol=max(len(r.cells) for r in t.rows)
    maxw=[1]*ncol
    for r in t.rows:
        for i,c in enumerate(r.cells):
            if i<ncol: maxw[i]=max(maxw[i],min(len(c.text),40))   # cap para que una col no domine
    tot=sum(maxw); widths=[max(750,int(CONTENT_W*w/tot)) for w in maxw]
    tblPr=tbl.tblPr
    for el in tblPr.findall(qn('w:tblLayout')): tblPr.remove(el)
    lay=OxmlElement('w:tblLayout'); lay.set(qn('w:type'),'fixed'); tblPr.append(lay)
    for el in tblPr.findall(qn('w:tblW')): tblPr.remove(el)
    tw=OxmlElement('w:tblW'); setw(tw,sum(widths)); tblPr.append(tw)
    grid=tbl.find(qn('w:tblGrid'))
    if grid is not None:
        for i,gc in enumerate(grid.findall(qn('w:gridCol'))):
            if i<ncol: gc.set(qn('w:w'),str(widths[i]))
    for r in t.rows:
        for i,cell in enumerate(r.cells):
            if i>=ncol: continue
            tcPr=cell._tc.get_or_add_tcPr()
            for w in tcPr.findall(qn('w:tcW')): tcPr.remove(w)
            tcw=OxmlElement('w:tcW'); setw(tcw,widths[i]); tcPr.append(tcw)
doc.save(docx)
PY

rm -f .build-pulso.md
echo "OK -> $OUT"
