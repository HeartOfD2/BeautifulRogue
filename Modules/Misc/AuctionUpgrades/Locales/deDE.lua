-- Shared file: the source is BeautifulAHUpgrades (Shared/Locales/deDE.lua); change it there and sync, never here.
-- German texts of the shared Auction House engine (read through A.Text; missing keys show the English key).
-- Shared file: BeautifulAHUpgrades is the source; BeautifulRogue gets a copy through tools/sync_shared.py.
local _, ns = ...
local A = ns.AHU
A.TEXTS = A.TEXTS or {}

A.TEXTS.deDE = {
    ["Upgrades from"] = "Upgrades ab",
    ["new"] = "neu",
    ["DECIMAL_SEPARATOR"] = ",",
    ["Only Pawn upgrades"] = "Nur Pawn-Upgrades",
    ["Shows only items that Pawn rates as an upgrade for you (same check as Pawn's green arrows)."] =
        "Zeigt nur Gegenstände, die laut Pawn ein Upgrade für dich sind (dieselbe Prüfung wie Pawns grüne Pfeile).",
    ["Minimum upgrade in percent (0 = every upgrade). Empty slots always count."] =
        "Mindest-Verbesserung in Prozent (0 = jedes Upgrade). Leere Plätze zählen immer.",
    ["One-handed weapons are compared with main and off hand, main-hand-only weapons with the main hand."] =
        "Einhandwaffen werden mit Waffen- und Schildhand verglichen, reine Waffenhand-Waffen nur mit der Waffenhand.",
    ["/g: upgrade percent per gold of the lowest price (higher is better value)."] =
        "/g: Prozent Verbesserung je Gold des günstigsten Preises (höher = besseres Preis-Leistungs-Verhältnis).",
    ["Checked %d of %d, %d upgrades shown."] = "Geprüft: %d von %d, %d Upgrades angezeigt.",
    ["Loading more results..."] = "Lade weitere Ergebnisse ...",
    ["Pawn is not loaded; the filter is unavailable."] = "Pawn ist nicht geladen; der Filter ist nicht verfügbar.",
    ["Waiting for Pawn to finish loading..."] = "Warte, bis Pawn fertig geladen ist ...",
    ["Sort: AH"] = "Sort.: AH",
    ["Sort: %"] = "Sort.: %",
    ["Sort: /g"] = "Sort.: /g",
    ["Left-click: AH order, then by upgrade %, then by %/gold (best first)."] =
        "Linksklick: AH-Reihenfolge, dann nach Upgrade-%, dann nach %/Gold (Bestes zuerst).",
    ["Right-click: back to the AH order."] = "Rechtsklick: zurück zur AH-Reihenfolge.",
    ["Best visible scale"] = "Beste sichtbare Skala",
    ["Pawn scale"] = "Pawn-Skala",
    ["Pawn scale: %s"] = "Pawn-Skala: %s",
    ["Click: choose the Pawn scale. \"Best visible scale\" takes the biggest upgrade of all scales shown in Pawn."] =
        "Klick: Pawn-Skala wählen. „Beste sichtbare Skala“ nimmt das größte Upgrade aller in Pawn angezeigten Skalen.",
    ["The chosen scale is hidden in Pawn; the best visible scale is used."] =
        "Die gewählte Skala ist in Pawn ausgeblendet; es gilt die beste sichtbare Skala.",
    ["Empty slots come first; while % or /g is active, the AH column headers do not change the order."] =
        "Leere Plätze stehen oben; solange % oder /g aktiv ist, ändern die AH-Spaltenköpfe die Reihenfolge nicht.",
}
