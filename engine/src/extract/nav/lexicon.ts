/** Multilingual words for chapter navigation (ENGINE.md 4). Lower-case. */

export const NEXT_WORDS: readonly string[] = [
  'next', 'next chapter', 'next episode', 'next ch', 'newer',
  '次', '次へ', '次の話', '次話', '다음', '다음화', '다음 화', '下一', '下一章', '下一话', '下一話', '下一頁',
  'siguiente', 'próximo', 'proximo', 'suivant', 'weiter', 'nächste', 'nächstes', 'avanti', 'successivo',
  'следующая', 'следующая глава', 'далее', 'berikutnya', 'selanjutnya', 'tiếp', 'chương sau', 'sonraki',
];

export const PREV_WORDS: readonly string[] = [
  'prev', 'previous', 'previous chapter', 'previous episode', 'prev chapter', 'prev ch', 'older',
  '前', '前へ', '前の話', '前話', '이전', '이전화', '이전 화', '上一', '上一章', '上一话', '上一話', '上一頁',
  'anterior', 'précédent', 'precedent', 'zurück', 'vorherige', 'vorheriges', 'precedente', 'indietro',
  'предыдущая', 'предыдущая глава', 'назад', 'sebelumnya', 'trước', 'chương trước', 'önceki',
];

export const NEXT_ARROWS = ['›', '»', '→', '>', '>>', '⟩', '▶', '❯', '⇨'];
export const PREV_ARROWS = ['‹', '«', '←', '<', '<<', '⟨', '◀', '❮', '⇦'];

export const CHAPTER_LIST_PATTERN =
  /\b(?:all chapters|chapter list|chapters|episode list|episodes|table of contents|index|back to (?:manga|manhwa|series|title|comic|novel|info|details))\b|목록|目录|目次|목차|índice|sommaire/i;
