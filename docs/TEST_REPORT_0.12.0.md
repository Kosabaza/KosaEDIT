# KosaEdit 0.12.0 (37) — raport walidacji

Data: 19 października 2026. Poprzednia wersja: 0.11.1 (36).

## Wynik

**PASS: 55 zestawów regresyjnych oraz 460 testów SwiftPM w 58 zestawach.** Sprawdzono 1682 klucze lokalizacji na język, siedem negatywnych przypadków dowodu wydania oraz zgodność 533 plików przez bramkę i pakowanie.

Gotowy pakiet: `build/KosaEdit.app`, arm64, macOS 14+. Poprzednią wersję 0.11.1 (36) zachowano w `build/KosaEdit.previous.app`. Podpis ad hoc przeszedł `codesign --verify --deep --strict`; zweryfikowano 25 pozycji manifestu zasobów, sześć PDF, ikonę, lokalizacje i pakiet Companion 0.4.1. Produkcyjnej aplikacji nie uruchamiano.

## Wdrożone punkty 1, 3, 6, 10 i 11

- Companion 0.4.1: STOP/DISARM usuwa wcześniejsze niewysłane zwykłe polecenia i otrzymuje priorytet po aktualnym HTTP. TTL wynosi 2 s także podczas rozwijania zmiennych, kolejka ma limit 32. Offline odrzuca niewysłane zadania, reconnect ich nie odtwarza. Trwający POST kończy się normalnie; STOP i TTL nie cofają wysłanych skutków. Nowe zachowanie wymaga importu modułu 0.4.1 w Companion.
- Media: inspekcje mają limity czasu, współdzielone subskrypcje i anulowanie. Collect portable project sprawdza miejsce, kopiuje wspólne źródła raz, raportuje pliki/bajty, udostępnia Cancel i publikuje dopiero kompletny folder. Open/Recent/Startup/Recovery dekodują dokument w tle i odrzucają spóźnione wyniki po zmianie sesji lub edycji. Celowy końcowy flush odzyskiwania przy podmianie dokumentu pozostaje synchroniczny.
- Timeline: licznik zaznaczonych, ukrytych i utworów; Show selected odsłania dostępne tory i dopasowuje widok. Ujęcie z innego utworu włącza Whole setlist, bez zmiany aktywnego utworu, timecodu i transportu. Remove hidden from selection nie kasuje ujęć. Ujęcie poza granicami własnego utworu pozostaje ukryte.
- Klawiatura: 36 indywidualnie konfigurowanych akcji, wykrywanie konfliktów i kombinacji zarezerwowanych, Default/Reset oraz zapis/import/eksport mapy. Przeniesienie klawisza między akcjami przeżywa ponowne wczytanie. Zasady fokusu i natywnej edycji tekstu pozostają aktywne.
- Zbiorcze dopasowanie: jeden odczyt dźwięku koncertu dla wielu utworów z audio odsłuchowym, odrębne wyniki i kandydaci, wymagany Preview przed wyborem do Apply, wspólne zatwierdzenie i jeden Undo. Zmieniony projekt/sesja/plik/uprawnienia unieważnia wynik. Czasy utworów, ujęcia, markery i audio pozostają bez zmian.

AppStore: **439/0**, silnik: **135/0**, inspekcje mediów: **15/0**, natywny timeline: **62/0**, klawiatura: **203/0**, dopasowanie/preview: **285/0**. Pięć nowych testów Core obejmuje kopiowanie przenośnego projektu, anulowanie i brak częściowej publikacji. Ukierunkowany test dopasowania miał dodatkowo cztery rendery EN/PL i wynik 289/0.

## Zakres testów interfejsu i odczytu dokumentów

Edytor skrótów renderowano jako rzeczywisty widok produkcyjny w ukrytym oknie. Save/Default i stan disabled sprawdzono przez fixture przechwytujący niezmienione callbacki; nie jest to test fizycznego klikania. Sprawdzono cztery natywne rendery zbiorczego dopasowania EN/PL przy 1100×760 i 900×620. Zastosowano prywatne pliki WAV/MOV z rzeczywistym dźwiękiem i algorytmem dopasowania.

Starsze regresje dokumentów używają wyłącznie w wygenerowanym źródle testowym jawnego adaptera synchronicznego harmonogramu. Produkcyjny dekoder, walidacja i obsługa zakończenia pozostają wspólne. Nowe testy otwierania/startu/odzyskiwania i ochrony sesji sprawdzają rzeczywisty asynchroniczny harmonogram. Adapter nie występuje w produkcyjnej aplikacji.

Pierwsza próba pełnej bramki zatrzymała się na nieaktualnej asercji: fixture oczekiwał pominięcia Cmd+Delete przez resolver, mimo że jest to udokumentowany domyślny alias usuwania. Produkcji nie zmieniano; poprawiono oczekiwanie i dodano kontrole natywnej edycji tekstu oraz zwalniania aliasów po remapowaniu. Zachowano log pierwszej próby, a po poprawce uruchomiono całą bramkę od początku.

## Wydajność i granice pomiarów

```text
Clock 25k shots 5ms lateness count=455 p50=0.042 ms p95=1.589 ms max=8.845 ms
Clock update interval count=68 p50=34.968 ms p95=36.325 ms max=39.042 ms
Conductor publish 1000 songs/40000 shots median_ms=0.0007885000668466091 samples=[0.0010514999739825726, 0.0007877498865127563, 0.0007805000059306622, 0.0008065830916166306, 0.0007885000668466091]
TIMELINE BENCHMARK mode=final shots=20000 cuts=80 cutRoots=0 cutWallMs=1153.860 resizeSteps=160 resizeRoots=0 resizeWallMs=8121.581 httpCount=1070 httpP95Ms=1.688 httpMaxMs=5.089 httpErrors=0 stateAgeP95Ms=206.584 stateAgeMaxMs=274.947 publicationGapMaxMs=278.439
```

Są to pomiary programowe na tej maszynie, nie pomiar FPS ani fizycznego opóźnienia miksera. Regresje używały inertnych adapterów, loopback i prywatnych materiałów QA. Nie używano fizycznego ATEM, HyperDecka, generatora LTC ani kart audio/capture i nie przeprowadzano odsłuchu na sprzęcie.

## Dokumentacja i dowody

Sześć PDF PL/EN: 297 stron, 558 kontroli bez błędów. Przejrzano 34 arkusze kontaktowe i 41 pełnych stron. Schemat projektu 1 oraz API 0.7 / Feedback 1 pozostają zgodne. Moduł Companion ma wersję 0.4.1.

- Lista wszystkich zestawów i metryki: `docs/qa/2026-10-19-v0.12.0/validation-summary.json`.
- Pełny log: `release-tests.log`; SHA-256 `2a3b352979f303aa806e5ca5607bf38a73dec4e641c2e11edcaf33e7ea933f20`.
- Dowód wydania: `release-validation.json`; SHA-256 `fd5fc5a186b1a4b1d97c8d1d51929237719618a02e8f9fcc95ed5659271bbda0`.
- Pakiet: `package-verification.json` i `package-build.log`.
- Dokumentacja: `documentation/documentation-source-freeze.json` oraz rendery i raporty QA.

## English summary

KosaEdit 0.12.0 (37) passed all 55 regression wrappers and 460 SwiftPM tests in 58 suites. The packaged arm64/macOS 14+ application was ad-hoc signed and deeply verified; all 533 validated inputs stayed unchanged. Six bilingual PDFs passed 558 checks across 297 pages.

The release implements urgent Companion STOP/DISARM handling with TTL/offline cancellation, cancellable background media/document work, explicit hidden-selection controls, a per-action keyboard map and reviewed batch concert matching with atomic Undo. Hidden-window callback checks are distinguished from physical UI clicks, and generated legacy scheduling adapters from new production-async tests. No production application or physical show hardware was operated.
