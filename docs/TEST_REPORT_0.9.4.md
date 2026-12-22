# KosaEdit 0.9.4 (23) — testy i wydanie

14 października 2026 / 14 October 2026. Zakres: LTC LOCK obok ARM, układ Switcher status, chronologiczny import WAV/LTC i poprawny status REC przełączeń.

## Wynik

**1563 kontroli programowych zaliczonych, zero błędów i ostrzeżeń w końcowych przebiegach.** Wynik obejmuje sześć aktualnych zestawów poniżej. Core zawiera cztery nowe testy sortowania, AppStore trzy testy importu, dwanaście stanu REC i siedem zgody LTC. Pięć nowych przypadków Conductora mieści się w 101. Nie doliczono wcześniejszych wydań, diagnostycznych powtórek, pośredniego AppStore255 ani kontroli PDF/pakietu.

| Zestaw | Zaliczono | Dowód |
| --- | ---: | --- |
| Core — 39 suites | 323 | [log](qa/2026-10-14-v0.9.4/core.log) |
| AppStore | 262 | [log](qa/2026-10-14-v0.9.4/appstore-ltc-context-final.log) |
| Conductor | 101 | [log](qa/2026-10-14-v0.9.4/conductor.log) |
| Native workspace PL/EN | 751 | [log](qa/2026-10-14-v0.9.4/workspace-host.log) |
| Real WAV LTC scanner | 114 | [log](qa/2026-10-14-v0.9.4/wav-ltc-scanner.log) |
| Remote state encoder | 12 | [log](qa/2026-10-14-v0.9.4/remote-state-encoder.log) |

[Raport maszynowy](qa/2026-10-14-v0.9.4/regression-summary.json).

## LTC LOCK i zapis przełączeń

Górny LTC LOCK znajduje się bezpośrednio obok ARM. Pokazuje kłódkę, własny zielony/ciemny wygląd oraz ON/OFF (PL WŁ./WYŁ.). Uruchamia istniejący Follow LTC; nie zastępuje samego monitorowania wejścia. ON oznacza włączone podążanie także przy oczekiwaniu lub holdover, a poprawność odebranego sygnału nadal wskazuje panel LTC i podpowiedź przycisku. Dotychczasowe zasady 1×, rozbrojenia i pauzy pozostają takie same. Stop jest dostępny także po zniknięciu urządzenia i zachowuje monitoring.

REC przełączeń ma jawny czerwony stan ON, ciemny OFF i Pending / Oczekiwanie. Wygląd nie polega już na `.tint`, które było przesłaniane przez odziedziczony styl przycisku. Stan aktywny pochodzi z potwierdzenia silnika: start jest ciemny do potwierdzenia, a stop czerwony do potwierdzenia. Pending pozostaje klikalne; kolejny klik odwraca żądaną intencję. Capture A/V pozostaje odrębnym zapisem.

AppStore i Conductor kojarzą konkretny START/STOP z projektem i identyfikatorem polecenia. Starszy odczyt nie odwraca nowego kliknięcia ani nie przywraca START po potwierdzonym nowszym STOP. Testy odtwarzają stary odczyt sprzed REC, szybkie START/STOP/START, nowszy Stop, pauzę, ARM, zmianę utworu/projektu, odrzucony start i końcowe domknięcie. Test 120 równych potwierdzonych odczytów daje zero dodatkowych publikacji AppStore, więc zmiana nie przywraca przebudowy paneli przy każdym tyknięciu.

Niezależny przegląd potwierdził poprawność REC i wykrył starszą lukę przy opóźnionej zgodzie macOS na mikrofon. Odpowiedź teraz sprawdza zapamiętany projekt, fps, kartę/kanał i aktualną dostępność wejścia przed uruchomieniem LTC lub pokazaniem odmowy. Siedem przypadków obejmuje bieżącą zgodę/odmowę, zmianę projektu/fps/wejścia, odłączenie i zmniejszenie liczby kanałów. Wywołano faktyczną funkcję obsługi odpowiedzi z adapterem testowym; nie wysyłano prawdziwego zapytania macOS o zgodę.

## Układ wyjść i natywny interfejs

Switcher status ma dwie trwałe kolumny: po lewej połączenie, informacje, przyciski i filtry; po prawej kafelki M/E Program/Preview i AUX. Każda kolumna przewija się pionowo osobno; w panelach węższych niż czytelna zawartość jest przewijanie poziome. Ustawienia widoczności, sterowania i zapisu zachowują znaczenie i dane projektu.

751 aktualnych kontroli workspace obejmuje dotychczasowy interfejs, nowe widoki transportu PL/EN, faktyczny podgląd importu oraz **24 warianty panelu statusu**: szerokości160/240/380/900 i wysokości110/180/350, każdy w PL/EN. Prawdziwe NSScrollView potwierdzają wspólną wysokość i poziome położenie kolumn, dostęp do ich końców, przewijanie do ostatniego wyjścia oraz brak przycięcia dolnej krawędzi przy stale widocznych paskach macOS. Nie trzeba było zmieniać geometrii produkcji po tych próbach.

Test obrazu faktycznego NSHostingView wykrywa widoczny czerwony REC: **2063 czerwone piksele EN /2508 PL** dla ON wobec **0** dla OFF. Pending przy starcie zachowuje ciemny wygląd. Przy tym samym stanie ARM włączenie LTC dodaje zielony obszar po prawej stronie ARM: EN 4600 wobec 1750 pikseli, PL 5214 wobec 2258. To weryfikuje rzeczywiste malowanie, a nie tylko wartość flagi modelu. [Walidacja natywna](qa/2026-10-14-v0.9.4/native-ui-validation.json), [obrazy PL/EN](qa/2026-10-14-v0.9.4/ui).

Okna są prywatne i nigdy nie zostały wyświetlone ani aktywowane. W takim trybie SwiftUI nie udostępnia wirtualnego drzewa AX; wcześniejsze diagnostyczne próby AX zastąpiono rzeczywistą geometrią AppKit i testem koloru obrazu. Dostępności AX nie deklaruje się jako przetestowanej. Początkowy scroll lazy grid wymagał ponownego pomiaru po materializacji wierszy; końcowe porównanie sprawdza dostęp do całej zawartości.

## Chronologiczny import WAV

Podgląd jest porządkowany po zakończeniu całego skanowania według `detectedStartFrame`, niezależnie od kolejności wyboru plików i nadejścia wyników. Błędne/oczekujące wiersze pozostają widoczne. Nazwy, lokalne edycje, identyfikatory wierszy i pochodzenie LTC są zachowane. Zatwierdzanie układa nowe utwory według ostatecznego początku, także po ręcznej zmianie TC; równe wartości zachowują oryginalną kolejność wyboru dla jednoznacznych komunikatów. Kolizja nadal odrzuca całość. Istniejącej ręcznej kolejności setlisty nie sortuje się ponownie.

Przykład: wybrane 01:30,01:10,01:20 dają podgląd01:10,01:20,01:30. Zmiana 01:30 na 01:05 daje nową paczkę 01:05,01:10,01:20. Import zachowuje jeden Undo/Redo, bieżący zegar i referencyjny odtwarzacz, oryginalne metadane LTC oraz brak przypisania LTC do audioPath. 114 testów rzeczywistych WAV ponownie potwierdza dekodowanie, kanały/fps/DF, granice, błędy i strumieniowe anulowanie; nie zmieniono algorytmu dekodera.

## Dokumentacja i pakiet

Sześć PDF PL/EN ma **164 strony**: Manual54/54, Companion16/16, Changelog12/12. **160 kontroli dokumentów**, zero błędów. Wszystkie strony wyrenderowano i sprawdzono; drugi agent porównał nowe opisy z kodem i obejrzał 24 strony w pełnym rozmiarze. Po aktualizacji finalnych obrazów cztery zmienione strony obejrzano ponownie, a 160 pozostałych zachowało identyczne hashe. Root dodatkowo sprawdził nowe instrukcje LTC/REC i panelu wyjść. Usunięto osierocone wiersze, zachowując pełną treść, skróty i historię. [QA](qa/2026-10-14-v0.9.4/documentation-qa.json), [przegląd](qa/2026-10-14-v0.9.4/documentation-review.md).

Pakiet **0.9.4 (23)** przeszedł `codesign --verify --deep --strict`; arm64, minimum macOS14. SHA-256 podpisanej binarki: `c01f901006b749a831c7a328c1b7795481f2f2ff54eb64c51f1934ff56868b62`. Wszystkie sekcje kodu/danych odpowiadają kompilacji release zawierającej końcowy guard zgody LTC. Po 1138 kluczy językowych jest zgodnych w JSON, strings i pakiecie. Sześć PDF odpowiada finalnym output i manifestowi dokumentów; zaakceptowana ikona jest identyczna. **310 zamrożonych plików wejściowych** i osobny manifest dokumentów pozostały zgodne po pakowaniu. Schemat1, Companion0.2.0 / API0.5 / Feedback1 pozostają bez zmian. [Kontrola pakietu](qa/2026-10-14-v0.9.4/package-content.json), [build](qa/2026-10-14-v0.9.4/package-build-final.log).

Testy korzystają z prywatnych preferencji, niewidocznych okien, syntetycznych plików i adapterów bez połączenia ze sprzętem. Nie zmieniono ani nie restartowano uruchomionej aplikacji i niezapisanego projektu użytkownika. Nie uruchamiano fizycznego LTC, ATEM, capture, serwera ani odsłuchu; nie używano schowka użytkownika. Próby fizycznego sterowania i odsłuchu są osobną akceptacją. Zapisz obecną pracę przed ręcznym ponownym uruchomieniem nowego build/KosaEdit.app.

## English

**1563 software checks passed, zero final failures/warnings**: Core323/39 suites, AppStore262, Conductor101, native workspace751, real WAV114 and remote encoder12. Earlier releases, intermediate/diagnostic repeats and PDF/package checks are excluded.

LTC LOCK sits beside ARM, explicitly shows enabled following, and keeps passive monitoring separate. REC now paints a confirmed red ON/dark OFF and Pending, with project/command acknowledgement preventing stale samples and retired starts from overwriting a newer request. Delayed microphone responses reject a changed project, FPS, input/channel or unavailable device before starting LTC or displaying a denial.

Real private NSHosting/NSScrollViews verify side-by-side controls/output columns in 24 dimension/language variants, full scroll reach and legacy-scrollbar geometry. Bitmap comparisons verify the actual REC/LTC colors. Virtual AX nodes are unavailable in never-visible windows, so AX acceptance is explicitly excluded. No window, device, network or audible playback was activated.

Completed WAV previews follow decoded TC order; new imports follow their final edited start times with stable selection ties, atomic Undo, original provenance and existing setlist order retained. All six PDFs provide 164 rendered/inspected pages and 160 passing checks. The signed arm64/macOS14+ package passes binary-section/resource integrity and source/document freeze checks. Save current work before manually restarting the application.
