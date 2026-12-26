"""Lernt aus out/x.i16 und out/y.tsv (Job „hose“), wie sehr jedes Bildmerkmal für eine Hose spricht, und schreibt Ascend/Hose.bin.
Aufruf: python3 ci/vision/hose.py out Ascend/Hose.bin"""
import sys
import numpy as np
from sklearn.linear_model import LogisticRegression

ordner, ziel = sys.argv[1:3]
# Beim Speichern mal vier und bei eins gedeckelt, also zählt höchstens ein Viertel. Genauso rechnet Pants.swift.
x = np.fromfile(f"{ordner}/x.i16", dtype="<i2").reshape(-1, 768).astype(np.float32) / 32767 / 4
y = np.array([int(z.split("\t")[0]) for z in open(f"{ordner}/y.tsv")])
m = LogisticRegression(C=3, max_iter=4000, class_weight="balanced").fit(x, y)
# So hoch, dass ein einzelnes fremdes Bild in etwa 6 von 100 Fällen durchgeht. Gebraucht werden viele hintereinander.
schwelle = np.quantile(m.decision_function(x)[y == 0], 0.94)
np.r_[m.coef_[0], m.intercept_[0] - schwelle].astype("<f4").tofile(ziel)
