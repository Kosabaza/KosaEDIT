# KosaEdit 0.10.1 (34) - awaria przy przeciąganiu timeline

Data: 2026-10-18. Logi i zanonimizowany opis awarii: `docs/qa/2026-10-18-timeline-scroll/`.

## Przyczyna potwierdzona w raportach

Raporty macOS z 04:35 i 19:46 dotyczą odpowiednio procesów 0.9.8 (30) i 0.9.10 (32). Oba pokazują przepełnienie stosu głównego wątku z tą samą ścieżką `scrubToPointer → onScrub → AppStore.seek → PlaybackState.apply → Published.sample → setSample → tick → tickScrub → scrubToPointer`. Zapisano ponad 2000 powtórzeń; najnowszy raport jawnie podaje `Thread stack size exceeded due to excessive recursion`.

Przy krawędzi widoku potwierdzenie seek powodowało kolejne przesunięcie viewportu, a to wyznaczało inny cel seek. Istniejąca ochrona przed dwukrotnym wysłaniem tej samej klatki nie przerywała pętli. Zmieniona geometria i duża liczba klatek na piksel ułatwiały jej powtarzanie. Ta ścieżka pozostawała również w źródłach 0.10.0 (33).

Awaria na górze stosu w formatowaniu timecodu lub w NSClipView była skutkiem wyczerpania stosu. Raporty nie wskazują na błąd SDK miksera ani dekodera wideo. Potwierdzone zdarzenie dotyczy przeciągania wskaźnika z przewijaniem krawędzi; nie ustalono odrębnej awarii wywoływanej samym kółkiem myszy.

## Naprawa

`setSample`, aktualizacja natywnego widoku i powiadomienia okna odświeżają obraz przez `render`, bez wywoływania interakcji scrub. Zdarzenia myszy i impuls timera są jedynymi źródłami przewijania przy krawędzi. Dodatkowe zabezpieczenia blokują zagnieżdżone tick, tickScrub, wysyłanie seek i ponowne wejście podczas renderowania. Zamknięcie widoku odłącza callback i wyłącza obsługę późnych zdarzeń wejścia.

Zachowano interpolację timecodu, natywny wskaźnik, Follow, ręczne przesuwanie, automatyczne przewijanie przy obu krawędziach, wirtualizację torów i J/K/L. Nie zmieniano sterowania ATEM, audio, formatu projektu ani API.

## Test przed i po poprawce

Nowy test łączy rzeczywiste `PlaybackState.$sample` z produkcyjnym koordynatorem. Callback seek od razu publikuje jego potwierdzenie, tak jak robi `AppStore.seek`. Wcześniejsze testy wyłącznie gromadziły cele seek, przez co nie odtwarzały pętli zwrotnej. Ustalony limit zagnieżdżenia pozwala wykryć stary błąd bez wywoływania awarii procesu testowego.

| Zestaw | Wynik | Log |
| --- | --- | --- |
| Ta sama regresja, zachowany kod przed poprawką | 39 poprawnych / 31 wykrytych błędów; oczekiwany exit 1 | scroll-baseline.log |
| Ta sama regresja, kod po poprawce | 70 poprawnych / 0 błędów | scroll-regression.log |
| Istniejący natywny host timeline | 58 / 0 | timeline-host.log |
| Pełny pakiet Core | 431 testów / 54 zestawy / 0 błędów | core.log |

Sprawdzono cztery skale, oba kierunki, odświeżanie samą próbką zegara, jawne zagnieżdżenie callbacku, brak powtarzania tej samej klatki, utwory z takim samym źródłowym TC, zakończenie przeciągania i zdarzenia po zamknięciu widoku. Próba 10 000 impulsów wykonała 10 000 rzeczywistych potwierdzeń seek przez publisher, z najwyżej jednym callbackiem na impuls i głębokością 1. Test natywnych zdarzeń mouse-down/drag/up używał fizycznie niewidocznego prywatnego okna: zero prób wyświetlenia i aktywacji.

Zachowany kod sprzed poprawki: `baseline/SmoothTimelineScrollView.swift`, SHA-256 `dd86140db8662fb45908fc45527391ec53b1eb10bae55850b4ad457654d2ce3e`. Skrypt `Scripts/test-timeline-scroll-crash.sh` przyjmuje opcjonalną ścieżkę do tego źródła, dzięki czemu porównanie można powtórzyć bez zastępowania kodu aplikacji.

Niezależny przegląd potwierdził przerwanie obu ścieżek raportowanych awarii i zachowanie Follow/przewijania przy krawędzi. Nie wykonywano nowego pomiaru FPS, odsłuchu ani próby z fizycznym mikserem. Nie restartowano aplikacji użytkownika ani nie sterowano jej urządzeniami.

## English summary

Both macOS crash reports show main-thread stack exhaustion in synchronous scrubbing feedback. A seek acknowledgement updated PlaybackState, which advanced edge input again and emitted another seek. Version 0.10.1 separates sample-driven painting from mouse/timer interaction, guards nested dispatch and disables stale input after teardown. The same regression yields 31 bounded failures before the patch and 70 passing checks afterward, including 10,000 actual publisher acknowledgements with one callback per pulse. Existing native host and Core gates pass. There is no new physical hardware or FPS claim.

## Pakiet i dokumentacja

`build/KosaEdit.app`: **0.10.1 (34), arm64, macOS 14+**, Release i podpis ad hoc. Zawiera 1543 zgodne klucze EN/PL, zaakceptowaną ikonę 3D i sześć aktualnych PDF: 269 stron (podręczniki 83/82, Companion 23/23, dzienniki zmian 29/29). Wszystkie 534 kontrole stron przeszły bez błędu; przejrzano 34 arkusze kontaktowe i 10 zmienionych stron w pełnym rozmiarze.

SHA-256 executable: `7b5505c12fc425dadb6b4f151095c1e8adeeccef4ba0885f58d3ac5ed9540dc2`. Moduł Companion 0.4.0 pozostaje bajtowo niezmieniony: `cd2a7d21a27b2296b594fa67cb187b5cf56fbbb3902ba6d3daa653c6c38dcae8`.

[Weryfikacja pakietu](qa/2026-10-18-timeline-scroll/package-content.json) porównuje sekcje kodu z buildem, wersję, podpis, zasoby, PDF i archiwum oraz hashe zamrożonych źródeł. Logi kompilacji: release.log i package-build.log. Po zapisaniu pracy zamknij obecną instancję i uruchom nowy pakiet; poprawka nie zmienia kodu już działającego procesu.
