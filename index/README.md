# Sonderbauvorhaben-Untertage.de

Diese Website ist als statische Startseite für den Verein vorbereitet und kann öffentlich im Internet veröffentlicht werden.

## Inhalt
- Öffentliche Startseite
- Vereinsnachrichten
- Projekt-Übersicht mit Bereichen für alle 16 Bundesländer
- Mitgliedsantrag
- Impressum und Vereinsinformationen

## Für Google und andere Suchmaschinen
Damit die Seite im Internet gefunden wird, muss sie auf einem öffentlichen Webserver liegen und eine echte Domain wie `sonderbauvorhaben-untertage.de` verwenden.

Dazu brauchst du:
1. eine Domain beim Provider registrieren
2. Hosting oder Webspace
3. DNS-Einträge für die Domain
4. die Dateien hier auf den Server hochladen
5. die Seite in Google Search Console anmelden

## Wichtige Dateien
- `index.html` – Hauptseite
- `robots.txt` – Suchmaschinen-Zugriff
- `sitemap.xml` – Sitemap für Suchmaschinen

## Empfehlung für die Veröffentlichung
Am einfachsten geht das mit:
- Netlify
- Cloudflare Pages
- GitHub Pages
- einem normalen Webspace-Provider

## Beispiel-Workflow mit Netlify
1. Dateien in ein Git-Repository hochladen
2. auf Netlify einloggen
3. neues Projekt importieren
4. Domain `sonderbauvorhaben-untertage.de` verbinden
5. Deploy starten
6. `robots.txt` und `sitemap.xml` automatisch mit veröffentlichen

## Wichtig
Die Datei `index.html` allein reicht nicht aus, damit Google die Seite findet. Sie muss online erreichbar sein.

## Veröffentlichung und laufende Pflege
- Vereinsregisternummer und Registergericht mit den aktuellen Vereinsunterlagen abgleichen.
- Datenschutzerklärung und Impressum mit den tatsächlichen Vereinsangaben, Anbieterbedingungen und Kontoeinstellungen abgleichen; Änderungen an Diensten oder Abläufen zeitnah nachführen.
- Die Supabase-RLS-Regeln und die Datenaufbewahrung für öffentliche Vereinsnachrichten müssen dem tatsächlichen Funktionsumfang entsprechen.

```text
https://sonderbauvorhaben-untertage.de/
```

## Nächster sinnvoller Schritt
Nachdem die Seite online steht, kannst du die Domain in Google Search Console eintragen und die Sitemap übermitteln.
