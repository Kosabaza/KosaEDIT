# KosaEdit 0.11.0 (35) — raport walidacji

Data: 18 października 2026. Poprzedni pakiet: 0.10.1 (34).

## Wynik

**PASS. Pełna bramka wydania: 54 zestawy regresyjne oraz 455 testów SwiftPM w 57 zestawach, bez błędów.** Dodatkowo przeszły kontrole 1593 kluczy lokalizacji na język i siedem negatywnych testów dowodu wydania. Końcowa aplikacja Release została zbudowana, podpisana ad hoc i sprawdzona przez `codesign --verify --deep --strict`.

Pakiet: `build/KosaEdit.app`. Architektura arm64, minimum macOS 14.0. Poprzedni pakiet zachowano jako `build/KosaEdit.previous.app` (0.10.1 / 34). Nie uruchamiano produkcyjnego KosaEdit ani nie sterowano fizycznym sprzętem.

## Zakres usprawnień

- Rozdzielono odświeżanie geometrii, metadanych i mediów timeline. Edycje nazw/opisów, bibliotek i konfiguracji torów zachowują niezmienione indeksy; zmiana geometrii przebudowuje zmieniony utwór. Automatyczne odświeżenia waveformów nie ponawiają statowania niezmienionych ścieżek przy każdej edycji tekstu.
- Dodano priorytet oczekujących komend ATEM nad odczytami tła. SDK pozostaje sekwencyjne. REC korzysta ze zdarzeń Program/Preview/AUX z czasem odbioru na Macu i historii zegara; odczyt pozostaje zabezpieczeniem. Diagnostyka wymaga rzeczywistego rozpoczęcia wysłania komendy przed rozpoznaniem obserwacji.
- Grupy ujęć można przesuwać oraz kopiować/wklejać z zachowaniem odstępów, kamer i tras. Kolizja, brak kamery, niejednoznaczny utwór lub blokada odrzucają całą operację. Operacja ma jeden Undo/Redo.
- Dodano rolling wspólnego cięcia przez Option+przeciągnięcie, podział Cmd+B i korektę cięcia Option+Left/Right o klatkę, z Shift o pięć. Prawa część podziału używa CUT i nie powtarza makra/alternatywy początku.
- Widoczność i blokady edycji torów kamera/wyjście zapisują się w projekcie. Ukrycie toru zachowuje automatykę i REC. Blokady chronią także wklejanie, usuwanie i przesuwanie zawartości utworów.
- Dodano status autozapisu, jawny błąd zapisu i do 30 wersji historii na UUID projektu. Przywrócenie jest niezapisaną zmianą z jednym Undo, naprawia wybór utworu/kamery i zachowuje bieżący plik, ustawienia połączeń oraz ochronę projektu.
- Menedżer mediów obsługuje zatwierdzane relinkowanie wspólnych ścieżek, wyszukiwanie jednoznacznych nazw i zebranie przenośnego folderu `Project.kosaedit + Media`. Zachowuje In/Out, TC i pozycje. Obejmuje oczekujące i ostatnie archiwum nagrania audio; Undo/Redo zmienia wyłącznie pasujące ID/ścieżki i zachowuje nowsze nagrania.
- Dostępy operatora jednej kamery, wszystkich nadchodzących ujęć, reżysera i Companion mają rozdzielone uprawnienia. Serwer egzekwuje zakres kamery i tryb podglądu. Parametr URL nie rozszerza uprawnień. Dawny kontroler jest opcjonalny i można go unieważnić niezależnie.
- Dziennik sesji i ślad sterowania są ograniczone. Eksport diagnostyczny obejmuje session.json, logi z redakcją aktywnych tokenów, performance.json i interface.json. Dostępność pętli UI jest odrębna od pomiaru FPS.
- HyperDeck otrzymał priorytet STOP, poprawny stan przyjęcia REC oraz łączenie nieaktualnych niewysłanych absolutnych seek/speed. Opóźnione operacje mediów/setlisty sprawdzają sesję dokumentu także przy ponownym otwarciu tego samego UUID.

## Wybrane wyniki pełnej bramki

| Zestaw | Wynik |
| --- | --- |
| SwiftPM Core | 455 testów / 57 zestawów / 0 błędów |
| Conductor | 135 / 0 |
| AppStore, historia, relink i Undo | 425 / 0 |
| Cache renderowania timeline | 74 / 0 |
| Skróty timeline | 179 / 0 |
| Interfejs natywny | 384 / 0 |
| Natywny routing myszy | 316 / 0 |
| Regresja awarii przewijania | 70 / 0 |
| Zaznaczanie grup w UI | 50 / 0 |
| Panele statusu i Capture | 1016 / 0 |
| Podgląd i Apply dopasowania audio | 256 / 0 |
| Uprawnienia sieciowe | 26 / 0 |
| API | 92 / 0 |
| Companion | 37 testów + 1 test IPC / 0 błędów |

Liczby dotyczą kontroli w zestawach; nie należy sumować ich jako niezależnych funkcji, ponieważ część wrapperów wykorzystuje wspólne scenariusze. Wszystkie 54 nazwy zestawów i środowisko są zapisane w `validation-summary.json`.

Testy UI używają prywatnych aplikacji QA. Większość okien jest ukryta; testy rzeczywistej kolejki zdarzeń mogą tymczasowo aktywować własne okno QA. Adaptery sterowania są inertne lub używają loopback. Test enumeracji audio potwierdził zachowanie domyślnego wejścia, wyjścia i wyjścia alertów macOS.

## Pomiary programowe

```text
Clock 25k shots 5ms lateness count=452 p50=0.000 ms p95=0.918 ms max=11.594 ms
Clock update interval count=67 p50=34.986 ms p95=35.684 ms max=35.922 ms
Conductor publish 1000 songs/40000 shots median_ms=0.0006747501902282238 samples=[0.0007646665908396244, 0.0006729168817400932, 0.0008019166998565197, 0.0006747501902282238, 0.0006666667759418488]
TIMELINE BENCHMARK mode=final shots=20000 cuts=80 cutRoots=0 cutWallMs=1219.754 resizeSteps=160 resizeRoots=0 resizeWallMs=8397.869 httpCount=1262 httpP95Ms=1.847 httpMaxMs=6.787 httpErrors=0 stateAgeP95Ms=203.884 stateAgeMaxMs=247.447 publicationGapMaxMs=246.681
```

Próba 20 000 ujęć i 40 kamer objęła 80 zmian aktywnego ujęcia i 160 kroków zmiany rozmiaru. Nie przebudowywały one korzenia hostowanego timeline. 1262 żądania HTTP zakończyły się bez błędów; p95 wyniosło 1,847 ms, maksimum 6,787 ms. Wartości wall time, wieku publikacji i HTTP nie są fizycznym opóźnieniem przełączenia miksera ani pomiarem renderowanych FPS.

Przyspieszony test logicznych dwóch godzin obejmuje 1 440 000 impulsów i 21 600 odcinków Program/Preview/AUX z kontrolą sum na wyjściach. **Nie jest dwugodzinnym testem czasu rzeczywistego ani endurance sprzętu.** Test zegara z 25 000 ujęć mierzy opóźnienie harmonogramowania względem impulsu 5 ms na tej maszynie, nie precyzję fizycznego cięcia.

## Dowód i pakowanie

Bramkę uruchomiono poleceniem `DEVELOPER_DIR=/Library/Developer/CommandLineTools zsh Scripts/release-gate.sh`, pakowanie przez `zsh Scripts/build-app.sh --validated`.

- `520` plików źródeł, fixture, skryptów i zasobów zachowało SHA-256 przez całą bramkę oraz pakowanie. Sześć PDF, TGZ Companion, narzędzia FFmpeg/ffprobe, źródła i licencje były wymagane.
- Dowód wydania: `build/release-validation.json`; zachowana kopia w katalogu QA. SHA-256: `d64108826ba97a485ac0d364c94d8e900f86ea4c0f7796b0391704ddea24202a`.
- Log testów: `docs/qa/2026-10-18-v0.11.0/release-tests.log`; SHA-256: `66fde673da792b25e8cdee3c66bb46db2964ba30f0aeddc41b399d4e01be5744`.
- Pakiet powstał w nowym katalogu etapowym i został opublikowany po kontroli podpisu. Zweryfikowano 25 plików manifestu zasobów, ikonę, lokalizacje, sześć PDF i archiwum/README Companion względem źródeł.
- SHA-256 manifestu zasobów: `0045a9591e825b47bcc7e023eb067d5f6a2880ebb773f366f31779b32f46f257`.
- SHA-256 podpisanego executable: `20d75b81f8c38da0d9fdd286df4a9d0ba873e9c3d03ed3038498a5d906926264`.
- Potwierdzenie: `docs/qa/2026-10-18-v0.11.0/package-verification.json`; log kompilacji: `package-build.log`.

Wstępne testy ujawniły nieaktualne zależności fixture po rozbudowie pól opisów i callbacków SDK oraz stare założenie WebKit o autoryzacji. Naprawiono zależności i zachowano kontrolę uprawnień/czytelności. Końcowy sukces dotyczy pełnej, ponowionej bramki na niezmienionych źródłach; wcześniejsze niepełne logi nie są dowodem wydania.

## Dokumentacja i granice

Sześć PDF PL/EN ma łącznie 283 strony: podręczniki 87/86, Companion po 23, dzienniki zmian po 32. Przeszły 518 kontroli; wyrenderowano wszystkie strony i przejrzano 34 arkusze kontaktowe oraz 31 pełnych stron. Manifest źródeł/obrazów/PDF: `documentation/documentation-source-freeze.json`. Wszystkie sześć plików w aplikacji jest bajtowo zgodnych z zatwierdzonymi publikacjami. Schemat projektu 1, moduł Companion 0.4.0, API 0.7 i Feedback 1 pozostają zgodne.

W tej sesji nie używano fizycznego ATEM-a, HyperDecka, generatora LTC, SSL/Scarlett ani capture. Nie wykonano odsłuchu na SSL/MacBooku, nowego pomiaru FPS ani procentowej poprawy względem poprzedniej wersji. Wcześniejsze pomyślne próby użytkownika ze sprzętem nie zastępują odbioru nowych kolejek i callbacków. Kolejny odbiór na stanowisku powinien obejmować synchronizację LTC, przełączenia/REC Program–Preview–AUX i zatrzymanie HyperDecka.

Zdarzenia SDK mają czas odbioru na Macu. Unieważnienie tokenu i DISARM nie cofają już wysłanych operacji. Bufory diagnostyczne są ograniczone i raportują nadpisanie/przepełnienie; brak próbek nie dowodzi zerowej latencji. Propozycja relinku według nazwy wymaga oceny operatora. Przenośny projekt i historia zachowują konfigurację/tokeny bez szyfrowania.

## English summary

KosaEdit 0.11.0 (35) passed all 54 regression wrappers, 455 SwiftPM tests, localization checks and seven negative release-proof checks. The staged arm64/macOS 14+ application was built, ad-hoc signed and deeply verified; its six reviewed PL/EN PDFs and Companion package match their source artifacts. All 520 validated inputs remained unchanged.

The release adds timeline cache isolation, group editing/Undo, rolling/split/nudge, lane visibility/locks, prioritized ATEM work and timestamped route recording, recovery history, reviewed relink/portable media, separate monitor/control roles, bounded diagnostics and HyperDeck queue fixes. Software metrics are synthetic and host-side. The accelerated two-hour replay is not a two-hour hardware endurance test. No production app or physical show hardware was operated during validation.
