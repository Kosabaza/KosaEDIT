# KosaEdit 0.8.4 (17) - rozciąganie ujęć, ikona i dzienniki zmian

14 października 2026 / 14 October 2026

## Wynik

**1014 kontroli programowych zaliczonych, 0 błędów w końcowych przebiegach.** Pełny Core i pięć zestawów dla stanu aplikacji, interfejsu, timeline i skrótów. Trzy wcześniejsze opcjonalne pominięcia interfejsu są poza sumą. Kontrole kompilacji harnessów, pakietu i PDF-ów także nie zwiększają liczby testów funkcjonalnych.

| Zestaw | Zaliczono | Dowód |
| --- | ---: | --- |
| Core, 34 suites | 275 | [Core](qa/2026-10-14-v0.8.4/core-final.log) |
| Stan aplikacji i projekty | 160 | [AppStore](qa/2026-10-14-v0.8.4/appstore-fixed.log) |
| Natywny interfejs | 328 | [UI](qa/2026-10-14-v0.8.4/user-interface-final.log) |
| Indeksy i plan przeciągania timeline | 53 | [Timeline](qa/2026-10-14-v0.8.4/timeline-render-cache-final.log) |
| Natywny host timeline | 54 | [Host](qa/2026-10-14-v0.8.4/timeline-host-final.log) |
| Klawiatura timeline | 144 | [JKL / strzałki](qa/2026-10-14-v0.8.4/timeline-keyboard-fixed.log) |
| **Razem** | **1014** | |

38 nowych kontroli UI jest częścią 328; 8 nowych kontroli planu przeciągania jest częścią 53. Nie liczymy ich ponownie. Historyczne 758 kontroli wersji 0.8.3 i dekodowanie audio offline są opisane w [raporcie 0.8.3](TEST_REPORT_0.8.3.md); nie dodajemy ich do sumy tego wydania.

## Rozciąganie ujęć

Dodano większe natywne uchwyty i kursor poziomej zmiany rozmiaru. Prawy uchwyt zachowuje początek i zmienia koniec; lewy zachowuje koniec i zmienia początek. Środek bloku nadal służy do przesuwania całego ujęcia. Podgląd zmienia się lokalnie, pokazuje klatki i TC, nie zapisuje projektu ani nie przewija zegara podczas ruchu.

Zmienna szerokość ma wyrównanie do lewej, a delta jest liczona w stałych współrzędnych ekranu. Usunięto wcześniejsze centrowanie nowego podglądu w starej ramce. Uchwyt aktywnego lewego gestu pozostaje zamontowany także poniżej progu 26 px; test potwierdza zachowanie końca i zatwierdzenie długości jednej klatki. Po zwolnieniu bardzo krótki blok może pokazywać tylko prawy uchwyt. Przybliżenie pomaga; jeśli blok nadal jest zbyt wąski, prawy uchwyt pozwala go wydłużyć, a Inspector/edytor zmienić początek.

Sprawdzono prawą/lewą krawędź, stały punkt zakotwiczenia, podgląd i zapis jednej klatki, kolizję z inną kamerą na tym samym wyjściu, niezależność Program/Preview/AUX, magnes, beat snap, brak zmiany projektu przed puszczeniem, pojedyncze Undo i brak Undo bez zmiany. Nowy zapis ponownie sprawdza projekt, format TC, oryginalne ujęcie, granice i aktualnych sąsiadów. Zmiana projektu/ujęcia/granic, nowa kolizja albo blokada ARM odrzucają nieaktualny gest.

Escape anuluje edycję krawędzi wyłącznie w oknie gestu. Lokalny monitor klawiatury istnieje tylko podczas trzymania uchwytu i jest usuwany po puszczeniu, anulowaniu lub demontażu widoku. Nie dodano globalnego monitora ani timera. Natywne testy potwierdzają L/K i strzałkę w prawo bezpośrednio po rozciąganiu i anulowaniu; pełny zestaw skrótów zachowuje pozostałe J/K/L, strzałki, zoom i reguły pól tekstowych.

Przeciąganie jest ograniczone do utworu i wolnego zakresu danego wyjścia. Wydłużenie utworu nadal wymaga dokładnej liczby klatek w Inspector/Add/Edit shot, zgodnie z 0.8.3. Interfejsy testowe używały prywatnych preferencji, adapterów inert i okien niepokazywanych na ekranie.

[Podgląd podczas rzeczywistego natywnego gestu](qa/2026-10-14-v0.8.4/interface-images/timeline-native-right-trim-en.png).

## Ikona i dokumenty

Plik master jest identyczny SHA-256 z ostatnim wygenerowanym obrazem: `4b0b79d4ab602da2a54ac95763f83e7c5074defbc60294a93f2deaffd0cf057a`. Sprawdzono rozmiar 1254 x 1254, alpha w narożnikach i zgodność z zaakceptowanym ICNS. Budowanie eksportuje rozdzielczości z mastera przed pakowaniem. CFBundleIconFile wskazuje ten ICNS; kopie główna i SPM są zgodne. Delegat aplikacji ustawia również tę ikonę przy uruchomieniu. Oryginalny znak i zaakceptowany efekt 3D pozostają zachowane. [Wybrany master](qa/2026-10-14-v0.8.4/selected-icon.json).

Dwa nowe dzienniki PDF PL/EN mają po **3 strony**. Zawierają porównanie 0.8.4 z 0.8.3 i historyczne 0.8.3 z 0.8.2, w tym tabele przed/po oraz zakres testów audio. Wszystkie sześć stron wyrenderowano i sprawdzono; po zmianach treści pierwsze strony ponownie skontrolowano, a pozostałe rastry były identyczne. Zero przekroczeń marginesów, przycięć, nakładania lub błędnych polskich znaków. [PDF QA](qa/2026-10-14-v0.8.4/changelog-pdf-review.md), [dane PDF](qa/2026-10-14-v0.8.4/changelog-pdf-qa.json).

Oba PDF-y są w menu Documentation. Cztery wcześniejsze podręczniki 0.8.3 i instrukcje Companion pozostają dołączone bez zmiany; dziennik opisuje uzupełnienia 0.8.4. Sprawdzono zgodność wszystkich sześciu kopii PDF w pakiecie.

## Pakiet i granice weryfikacji

`build/KosaEdit.app`: **0.8.4 (17)**, arm64, minimum macOS 14.0. Kompilacja release **44,40 s**, bez ostrzeżeń. Podpis ad hoc przeszedł `codesign --verify --deep --strict`. SHA-256 binarki: `4746a93bc20dbdd543d3fe5db7c1e18f975390344c47635e58a060e16aed273c`. Sprawdzono **926 kluczy na język**, zgodność JSON/strings i kopii w pakiecie, ikonę, PDF-y i zamrożone źródła. Companion pozostaje 0.2.0 / API 0.5 / Feedback 1; schemat projektu bez zmian. [Pakiet](qa/2026-10-14-v0.8.4/package-content.json), [źródła](qa/2026-10-14-v0.8.4/source-freeze.json).

Logi początkowych przebiegów pozostają diagnostyką. W środowisku testowym potrzebny jest jawny framework Swift Testing. Testy konkatenowanych źródeł uzupełniono o zależności TimelineViewport/TimelineDragPlan, pola nazw ujęć i aktualne argumenty stubu widoku; nie zastępują one kontroli rzeczywistego interfejsu.

Nie uruchamiano ani nie restartowano aplikacji użytkownika. Nie łączono fizycznego miksera, LTC, capture ani Companion. Nie wykonano odsłuchu SSL 2+ lub głośników MacBooka. To wydanie zachowuje mechanizm audio 0.8.3; nowe zmiany dotyczą gestów, ikony i dokumentacji.

## English

**1014 software checks passed with no failures in final runs:** Core 275, AppStore 160, native UI 328, timeline render/drag plan 53, native timeline host 54 and timeline keyboard 144. Three pre-existing optional UI skips and separate compilation/package/PDF checks are excluded. The 38 new UI and 8 new drag-plan checks are already included; historical 0.8.3 counts are not added again.

Visible native start/end grips use a resize cursor, stable screen-coordinate deltas and correctly anchored local preview. The end grip retains the start; the start grip retains the end. Tests verify a held left grip remains mounted down to a one-frame duration, current-route collisions, independent outputs, beat/magnet snapping, one Undo and stale-project/shot/bounds/ARM guards. Escape is limited to edge dragging in its own window. L/K and arrows remain usable immediately after trimming or cancellation. Mouse edits remain inside song bounds; explicit typed duration can extend the song under the existing 0.8.3 rules.

The icon master exactly matches the latest generated file; packaging exports and includes the approved ICNS, and the application delegate sets the same startup icon. Two bilingual changelog PDFs, three pages each, were fully rendered and visually checked with no layout defects. They compare 0.8.4 with 0.8.3 and 0.8.3 with 0.8.2 and are available in Documentation. The four existing 0.8.3 manuals/guides remain bundled; all six PDF copies match their outputs.

The arm64 **0.8.4 (17)** release targets macOS 14.0, compiled without warnings and passed deep/strict ad-hoc signature verification. All 926 translation keys and source/resource hashes were checked. The user's running application was not launched or restarted. No physical ATEM/LTC/capture/Companion or audible SSL 2+/MacBook test was performed; the reference-audio implementation remains the one introduced in 0.8.3.
