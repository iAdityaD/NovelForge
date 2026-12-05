/**
 * Classifier weights (ENGINE.md 2). Kept in one place so they are easy to
 * tune now and to replace with a trained model later.
 */
export const WEIGHTS = {
  chapterImages: {
    bias: -1,
    pages: 4.5, // scaled 0..1 by pages / 6
    urlKeyword: 1,
    navigation: 1,
    chapterSelect: 0.5,
    titleChapter: 0.75,
    longText: -2,
    ownChapter: 1,
  },
  chapterText: {
    bias: -1,
    text: 3.5, // scaled 0..1 by length / 3000
    paragraphs: 1, // scaled 0..1 by count / 12
    urlKeyword: 1,
    navigation: 1,
    titleChapter: 0.75,
    pages: -3,
    linkDensity: -3,
    ownChapter: 1,
    /** A series page with a summary is not a chapter. */
    ownSeries: -3,
  },
  titleDetails: {
    bias: -1,
    seriesLinks: 4, // one series' chapter links, scaled 0..1 by count / 12
    ownSeries: 1.5,
    ownChapter: -2,
    manySeries: -3, // links spread over many series: a home or updates list
    urlKeyword: -0.5,
    navigation: -1,
    pages: -2,
  },
  listing: {
    bias: -1,
    thumbnailLinks: 3.5, // scaled 0..1 by count / 12
    manySeries: 2,
    pages: -2,
  },
  other: {
    bias: 1.2,
  },
  /** Softmax temperature: lower is more decisive. */
  temperature: 1,
} as const;
