# KosaEdit 0.11.1 (36) — raport walidacji

Data: 18 października 2026. Poprzednia wersja: 0.11.0 (35).

## Wynik

**PASS: wszystkie 54 zestawy regresyjne oraz 455 testów SwiftPM w 57 zestawach.** Dodatkowo zweryfikowano 1596 kluczy lokalizacji na język, siedem negatywnych przypadków dowodu wydania i zgodność 520 plików przez całą bramkę oraz pakowanie.

Gotowy pakiet: `build/KosaEdit.app`, arm64, macOS 14+. Wersja 0.11.0 (35) została zachowana jako `build/KosaEdit.previous.app`. Podpis ad hoc przeszedł `codesign --verify --deep --strict`; zweryfikowano 25 pozycji manifestu zasobów, ikonę, lokalizacje, sześć PDF i archiwum Companion. Produkcyjnej aplikacji nie uruchamiano.

## Zmiany i potwierdzenie

- W Shot description dodano widoczne selektory nazw i opisów z list projektu. Kolejka i tryb sekwencyjny uwzględniają kamerę ujęcia; edycja grupowa udostępnia listy odpowiednie dla wszystkich wybranych kamer.
- Wybór wpisuje pełny tekst do szkicu. Ręczna edycja, Enter, Shift+Enter, Apply oraz Undo zachowują własne znaczenie. Stara pozycja menu po zmianie ujęcia lub zakresu nie nadpisuje nowego szkicu.
- Wybranie ujęcia, Next, Previous i zapis z przejściem dalej przenoszą znacznik na początek właściwego ujęcia tylko raz. Reload i wpisywanie tekstu nie ponawiają seek. Właściwy utwór jest rozpoznawany także przy powtarzającym się timecodzie.
- Wewnętrzne odtwarzanie zachowuje stan i prędkość. Aktywny Follow LTC, REC, blokada edycji i zmiana sesji dokumentu zachowują dotychczasowe zabezpieczenia. Nie wymuszono zmiany ustawienia Follow widoku.
- Prawa kolumna edytora przewija się; selektory są dostępne także w oknie 900×650.

AppStore: **430/0**, w tym pięć nowych scenariuszy śledzenia wyboru i blokad. Shot description UI: **71/0**; dotychczasowe pola opisów **38/0**, Cue descriptions **43/0**. Testy metadanych potwierdziły brak przeładowania silnika i zachowanie tożsamości odtwarzacza wideo.

Natywne menu oraz Enter/Shift+Enter sprawdzono na rzeczywistych kontrolkach AppKit w ukrytej aplikacji QA. SwiftUI nie udostępniało aktywnych publicznych zdarzeń myszy/AX w tym ukrytym oknie, dlatego Next/Previous/Reload/Apply i przełączniki batch sprawdzono przez fixture przechwytujący niezmienione produkcyjne callbacki. Nie stanowi to testu fizycznego klikania tych przycisków. Produkcyjne przyciski nie zostały zastąpione.

## Płynność i granice testów

Próba 20 000 ujęć obejmowała 80 zmian aktywnego ujęcia i 160 kroków zmiany rozmiaru: zero przebudów korzenia hostowanego timeline w obu częściach. 1286 żądań HTTP: zero błędów, p95 1,883 ms, maksimum 6,776 ms. Są to pomiary programowe na tej maszynie, nie pomiar FPS ani opóźnienia fizycznego miksera.

```text
Clock 25k shots 5ms lateness count=452 p50=0.000 ms p95=0.938 ms max=10.664 ms
Clock update interval count=67 p50=34.992 ms p95=35.684 ms max=35.981 ms
Conductor publish 1000 songs/40000 shots median_ms=0.0009213334415107965 samples=[0.0009213334415107965, 0.0008013334590941668, 0.0009318334050476551, 0.0009869167115539312, 0.0008345833048224449]
TIMELINE BENCHMARK mode=final shots=20000 cuts=80 cutRoots=0 cutWallMs=1249.861 resizeSteps=160 resizeRoots=0 resizeWallMs=8595.468 httpCount=1286 httpP95Ms=1.883 httpMaxMs=6.776 httpErrors=0 stateAgeP95Ms=207.115 stateAgeMaxMs=265.307 publicationGapMaxMs=266.286
```

Nie używano fizycznego ATEM-a, HyperDecka, generatora LTC ani kart audio/capture. Regresje sterowania używały inertnych adapterów i loopback; odsłuch na sprzęcie nie był częścią tej walidacji.

## Dokumentacja i dowody

Sześć PDF PL/EN ma 285 stron i przeszło 526 kontroli bez błędów. Wyrenderowano wszystkie strony; wizualnie sprawdzono 34 arkusze kontaktowe i 25 pełnych stron. Nowe ilustracje pokazują selektory obu pól. Poprzednią dokumentację zachowano w archiwum wersji 0.11.0. Schemat projektu 1 oraz Companion 0.4.0 / API 0.7 / Feedback 1 pozostają zgodne.

- Podsumowanie i lista 54 zestawów: `docs/qa/2026-10-18-v0.11.1/validation-summary.json`.
- Pełny log: `release-tests.log`; SHA-256 `7552265e2d91c4620d31afd3f8fd949e1519cd928a34944ec6aed648c2322b3d`.
- Dowód wydania: `release-validation.json`; SHA-256 `535824d4fe3ce43302df9e089d5dc585e0d31fec22b7077b6725aadd649eb6bc`.
- Pakiet: `package-verification.json` i `package-build.log`.
- Dokumentacja: `documentation/documentation-source-freeze.json` oraz raporty kontroli i rendery.

## English summary

KosaEdit 0.11.1 (36) passed all 54 regression wrappers, 455 SwiftPM tests, 1596 localization keys per language and seven negative release-proof checks. The staged arm64/macOS 14+ package was built, ad-hoc signed and deeply verified. All 520 validated inputs stayed unchanged.

Shot description now exposes camera-filtered project name/description lists and follows explicit shot selection with one seek, including Next/Previous and save-and-advance. Drafts, Undo, LTC/REC/lock guards, running speed and media identity are preserved. The editor scrolls in a compact window. UI evidence includes native menus and keyboard input; hidden-window SwiftUI button actions were verified through fixture-only captures of production callbacks rather than physical clicks. No production application or physical show hardware was operated.
