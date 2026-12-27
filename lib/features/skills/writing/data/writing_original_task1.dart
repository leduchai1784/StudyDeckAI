import '../models/writing_model.dart';

/// StudyDeck-authored practice, not a third-party exam or real survey.
const originalWritingTask1 = WritingPrompt(
  id: 'studydeck-original-task1-community-visits-v1',
  taskType: WritingTaskType.task1,
  category: WritingCategory.barChart,
  categoryLabel: 'Bar Chart',
  title: 'Community Centre Visits',
  promptText:
      'The bar chart shows the number of visits to a fictional community '
      'centre from January to June. Summarise the information by selecting '
      'and reporting the main features, and make comparisons where relevant.',
  minWords: 150,
  timeMinutes: 20,
  targetBand: '',
  sampleEssayBand8: '',
  originalChart: WritingOriginalBarChart(
    title: 'Monthly visits to a fictional community centre',
    unit: 'visits',
    maximum: 500,
    points: [
      WritingChartPoint('Jan', 240),
      WritingChartPoint('Feb', 270),
      WritingChartPoint('Mar', 210),
      WritingChartPoint('Apr', 320),
      WritingChartPoint('May', 390),
      WritingChartPoint('Jun', 360),
    ],
  ),
);

/// Stable identity and a separate source from the downloaded catalogue.
const originalWritingTask1Prompts = [originalWritingTask1];
