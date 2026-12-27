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

const originalWritingTask1Table = WritingPrompt(
  id: 'studydeck-original-task1-company-commutes-v1',
  taskType: WritingTaskType.task1,
  category: WritingCategory.table,
  categoryLabel: 'Table',
  title: 'Travel to Work',
  promptText:
      'The table shows the percentage of employees at a fictional company '
      'who used four different methods of transport to get to work in 2020 '
      'and 2025. Summarise the information by selecting and reporting the '
      'main features, and make comparisons where relevant.',
  minWords: 150,
  timeMinutes: 20,
  targetBand: '',
  sampleEssayBand8: '',
  originalChart: WritingOriginalTable(
    title: 'Employees by main method of travel',
    unit: '% of employees',
    rowHeading: 'Mode',
    columns: ['2020', '2025'],
    rows: [
      WritingTableRow('Car', [50, 35]),
      WritingTableRow('Bus', [25, 30]),
      WritingTableRow('Cycle', [10, 20]),
      WritingTableRow('Walk', [15, 15]),
    ],
  ),
);

const originalWritingTask1Line = WritingPrompt(
  id: 'studydeck-original-task1-library-loans-v1',
  taskType: WritingTaskType.task1,
  category: WritingCategory.lineGraph,
  categoryLabel: 'Line Graph',
  title: 'Printed and Digital Library Loans',
  promptText:
      'The line graph shows the number of printed and digital materials '
      'borrowed at a fictional library from 2020 to 2024. Summarise the '
      'information by selecting and reporting the main features, and make '
      'comparisons where relevant.',
  minWords: 150,
  timeMinutes: 20,
  targetBand: '',
  sampleEssayBand8: '',
  originalChart: WritingOriginalLineChart(
    title: 'Annual library loans',
    unit: 'thousand loans',
    maximum: 60,
    labels: ['2020', '2021', '2022', '2023', '2024'],
    series: [
      WritingLineSeries('Printed', [52, 48, 40, 35, 32]),
      WritingLineSeries('Digital', [15, 22, 32, 41, 48]),
    ],
  ),
);

/// Stable identities and a separate source from the downloaded catalogue.
const originalWritingTask1Prompts = [
  originalWritingTask1,
  originalWritingTask1Table,
  originalWritingTask1Line,
];
