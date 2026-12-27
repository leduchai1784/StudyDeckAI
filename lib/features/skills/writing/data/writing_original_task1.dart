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

const originalWritingTask1Pie = WritingPrompt(
  id: 'studydeck-original-task1-festival-budget-v1',
  taskType: WritingTaskType.task1,
  category: WritingCategory.pieChart,
  categoryLabel: 'Pie Chart',
  title: 'Local Arts Festival Budget',
  promptText:
      'The pie charts show how the budget of a fictional local arts festival '
      'was distributed among four categories in 2022 and 2025. Summarise '
      'the information by selecting and reporting the main features, and '
      'make comparisons where relevant.',
  minWords: 150,
  timeMinutes: 20,
  targetBand: '',
  sampleEssayBand8: '',
  originalChart: WritingOriginalPieChart(
    title: 'Festival budget by category',
    unit: '% of total budget',
    periods: ['2022', '2025'],
    rows: [
      WritingTableRow('Venue', [40, 30]),
      WritingTableRow('Staff', [25, 35]),
      WritingTableRow('Promotion', [20, 20]),
      WritingTableRow('Equipment', [15, 15]),
    ],
  ),
);

const originalWritingTask1Map = WritingPrompt(
  id: 'studydeck-original-task1-garden-layout-v1',
  taskType: WritingTaskType.task1,
  category: WritingCategory.map,
  categoryLabel: 'Map',
  title: 'Community Garden Layout',
  promptText:
      'The two maps show the layout of a fictional community garden in '
      '2005 and 2025. Summarise the information by selecting and reporting '
      'the main features, and make comparisons where relevant.',
  minWords: 150,
  timeMinutes: 20,
  targetBand: '',
  sampleEssayBand8: '',
  originalChart: WritingOriginalMap(
    title: 'Community garden',
    unit: 'schematic maps, not to scale',
    layouts: [
      WritingMapLayout('2005', [
        ['Orchard', 'Pond', 'Lawn'],
        ['Flower beds', 'Path', 'Lawn'],
        ['Parking', 'Entrance', 'Storage'],
      ]),
      WritingMapLayout('2025', [
        ['Play area', 'Pond', 'Café'],
        ['Flower beds', 'Path', 'Picnic area'],
        ['Parking', 'Entrance', 'Cycle rack'],
      ]),
    ],
  ),
);

const originalWritingTask1Process = WritingPrompt(
  id: 'studydeck-original-task1-notebook-process-v1',
  taskType: WritingTaskType.task1,
  category: WritingCategory.process,
  categoryLabel: 'Process',
  title: 'Recycled Paper Notebooks',
  promptText:
      'The diagram shows a simplified process used by a fictional workshop '
      'to produce notebooks from used paper. Summarise the information '
      'by selecting and reporting the main features, and make comparisons '
      'where relevant.',
  minWords: 150,
  timeMinutes: 20,
  targetBand: '',
  sampleEssayBand8: '',
  originalChart: WritingOriginalProcess(
    title: 'From used paper to notebooks',
    unit: 'illustrative sequence',
    steps: [
      WritingProcessStep('Collection', 'Used paper is collected.'),
      WritingProcessStep('Sorting', 'Unsuitable materials are removed.'),
      WritingProcessStep('Pulping', 'The selected paper is mixed with water.'),
      WritingProcessStep('Sheet forming', 'The pulp is pressed into sheets.'),
      WritingProcessStep('Drying and cutting', 'The sheets are dried and cut.'),
      WritingProcessStep('Binding', 'The sheets are bound into notebooks.'),
    ],
  ),
);

const originalWritingTask1Mixed = WritingPrompt(
  id: 'studydeck-original-task1-museum-visitors-v1',
  taskType: WritingTaskType.task1,
  category: WritingCategory.mixedGraph,
  categoryLabel: 'Mixed Graph',
  title: 'Museum Visits and Spending',
  promptText:
      'The bar chart and table show the annual number of visitors and the '
      'average amount spent by each visitor at a fictional museum between '
      '2021 and 2024. Summarise the information by selecting and reporting '
      'the main features, and make comparisons where relevant.',
  minWords: 150,
  timeMinutes: 20,
  targetBand: '',
  sampleEssayBand8: '',
  originalChart: WritingOriginalMixedChart(
    title: 'Museum visitors and spending',
    unit: 'two related datasets',
    bar: WritingOriginalBarChart(
      title: 'Annual museum visitors',
      unit: 'thousand visitors',
      maximum: 50,
      points: [
        WritingChartPoint('2021', 20),
        WritingChartPoint('2022', 28),
        WritingChartPoint('2023', 32),
        WritingChartPoint('2024', 40),
      ],
    ),
    table: WritingOriginalTable(
      title: 'Average spending per visitor',
      unit: '£ per visitor',
      rowHeading: 'Year',
      columns: ['Average spend'],
      rows: [
        WritingTableRow('2021', [8]),
        WritingTableRow('2022', [9]),
        WritingTableRow('2023', [10]),
        WritingTableRow('2024', [11]),
      ],
    ),
  ),
);

/// Stable identities and a separate source from the downloaded catalogue.
const originalWritingTask1Prompts = [
  originalWritingTask1,
  originalWritingTask1Table,
  originalWritingTask1Line,
  originalWritingTask1Pie,
  originalWritingTask1Map,
  originalWritingTask1Process,
  originalWritingTask1Mixed,
];
