# KosaEdit 0.8.3 (16)

14 października 2026 / 14 October 2026

## Polski

**Pełna długość ujęcia:** wartość 1.853 w Inspector była wynikiem przycinania do dostępnego zakresu podczas wpisywania, a nie stałym limitem. Pole **Duration · frames** używa szkicu i zapisuje całą liczbę po Enter lub wyjściu z pola. Wpisuj klatki bez separatorów, np. **10000**. Add/Edit shot zapisuje dokładną długość również poza dotychczasowy koniec utworu.

Udany zapis wydłuża tylko utwór ujęcia; nie przesuwa kolejnych piosenek. Przy Auto scene nie przekracza początku następnego utworu; zawsze pozostaje granica doby TC. Kolizja tego samego wyjścia lub przekroczenie granicy zgłasza błąd bez zmiany poprzednich czasów. Jawny Replace this time range nadal przycina/dzieli bloki. Jeden Undo cofa ujęcie i długość utworu razem. Until next cut / Set duration to song end zachowują obecny koniec utworu; domyślne 24 h i zasady Quick add pozostają dostępne.

**Odsłuch ze stałą wybraną szybkością:** podczas ciągłego natywnego odtwarzania player utrzymuje dokładnie wybrane tempo, np. 1x. Usunięto automatyczne zmiany szybkości w celu doganiania zegara. Sam drift nie wywołuje też cyklicznych seek. Różnicę pokazuje **Reference offset**; operator może użyć **Resync reference**, aby jednorazowo wyrównać sam materiał.

Polecenie startu/tempa jest pamiętane dla danego odtwarzacza. Przejściowe tempo 0 podczas oczekiwania na bufor nie ponawia tego samego startu. Przetwarzanie dźwięku ustawiane jest raz przy przygotowaniu materiału przez `.timeDomain`, z zachowaniem wysokości przy obsługiwanych natywnych prędkościach, zamiast wcześniejszego `.spectral`.

Start, zmiana kierunku, ręczny seek, rzeczywisty skok TC i granice fragmentu nadal ustawiają lub zatrzymują podgląd. **K** pauzuje, J/K/L zachowuje zakres do **8x**. Wstecz dźwięk jest wyciszony; kodek bez natywnego szybkiego odtwarzania nadal używa wyciszonego podglądu klatek. Zegar realizacji, timeline, ARM i sterowanie mikserem pozostają niezależne od odsłuchu.

Zmiana dotyczy ścieżek kodu podejrzanych o powtarzalne przerwy; nie stanowi potwierdzenia usunięcia zacięć na SSL 2+ lub wyjściu MacBooka. Przed próbą odsłuchaj materiał przez kilka minut przy 1x osobno na każdym używanym wyjściu, potem sprawdź pauzę, przewinięcie i Resync. Testy programowe bez odsłuchu nie potwierdzają płynności fizycznego wyjścia.

Zachowano listy nazw ujęć, zoom/Fit, długie ujęcia i ustawienia projektów. Companion pozostaje **0.2.0 / API 0.5 / Feedback 1**. Historyczny opis korekt szybkości w zmianach 0.8.1 opisuje tamtą wersję; bieżące podręczniki opisują stałe tempo 0.8.3.

**Własna ikona:** pakiet macOS korzysta z dostarczonego czerwonego znaku na grafitowym zaokrąglonym kaflu, bez napisu.

## English

**Complete shot duration:** the Inspector's 1.853 value came from clipping to the available range during typing, rather than a fixed limit. **Duration · frames** now holds a draft and saves the entire number on Enter or field exit. Enter frame counts without separators, such as **10000**. Add/Edit shot also saves exact duration beyond the previous song end.

A successful save extends only the shot's song, without moving later songs. With Auto scene, it cannot pass the next song's start; the TC day end always remains a limit. A same-output collision or exceeded boundary reports an error without changing previous timing. Explicit Replace this time range still trims/splits blocks. One Undo restores the shot and song together. Until next cut / Set duration to song end retain the existing song end; the 24 h default and Quick add placement rules remain available.

**Reference playback at the exact chosen speed:** during continuous native playback, the player keeps the selected rate, such as 1x. Automatic speed changes to chase the show clock have been removed. Drift alone does not trigger periodic seeks either. **Reference offset** shows the difference; **Resync reference** lets the operator align only reference media once, on request.

The player remembers its start/rate command. A temporary rate of 0 while waiting for data no longer repeats the same start. Audio processing is configured once per playback item with `.timeDomain`, preserving pitch at supported native speeds, instead of the previous `.spectral` algorithm.

Starting, changing direction, manual seeks, actual TC jumps and segment boundaries still align or stop preview. **K** pauses, and J/K/L retains speeds up to **8x**. Reverse audio remains muted; codecs without native fast playback still use silent frame preview. The show clock, timeline, ARM and switcher control remain independent of reference listening.

The change addresses code paths suspected of recurring interruptions; it does not confirm that SSL 2+ or MacBook output glitches are resolved. Before rehearsal, listen for several minutes at 1x on each intended output separately, then check pause, seeking and Resync. Software tests without listening do not establish physical output smoothness.

Shot name lists, zoom/Fit, long shots and project settings remain available. Companion remains **0.2.0 / API 0.5 / Feedback 1**. The historical 0.8.1 changelog describes that release's rate correction; current manuals describe the constant-rate behavior in 0.8.3.

**Custom icon:** the macOS package uses the supplied red mark on a rounded graphite tile, without text.
