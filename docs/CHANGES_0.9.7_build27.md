# KosaEdit 0.9.7 (27) — dostęp do dopasowania wideo / video matching access

## Polski

Funkcję **Dopasuj wideo według audio…** można otworzyć z menu Timeline, z góry panelu Reference media oraz z nagłówka dużego podglądu wideo. Nadal jest też w Preferencjach (⌘,). Moduł i zakładka mają tę samą nazwę. Pusty projekt wyświetla instrukcję dodania lub wybrania utworu, a wyszukiwanie preferencji rozpoznaje automatyczne dopasowanie fragmentu.

Wybierz utwór, wskaż muzyczne nagranie audio oraz pełny plik wideo tej samej realizacji. **Analyse soundtracks / Analizuj ścieżki dźwiękowe** wyszukuje fragment. Wybierz wynik, otwórz **Preview candidate / Podgląd dopasowania** i użyj **Apply matched segment / Zastosuj dopasowany fragment**. Istniejący algorytm, wymóg podglądu i zatwierdzania oraz Undo pozostają dostępne.

Po zapisaniu projektu zamknij starszą uruchomioną kopię i otwórz `build/KosaEdit.app`. Sama podmiana pliku aplikacji nie przeładowuje kodu działającego procesu.

## English

**Match video by audio…** is available in the Timeline menu, at the top of Reference media, and in the large video preview header, as well as Preferences (⌘,). The module title matches its preferences section. An empty project explains that a song must first be added or selected; preferences search also recognizes automatic fragment matching.

Select a song, choose its music recording and the full video of the same performance, then use **Analyse soundtracks → Preview candidate → Apply matched segment**. Save the project before quitting the older running copy and opening `build/KosaEdit.app`; replacing the bundle does not reload a running process.
