/// Newly authored StudyDeck practice, not imported from IELTS or Cambridge.
/// These keys are public practice content, never read from the cloud catalog.
abstract final class ReadingOriginalPractice {
  static const title = 'A library for bicycles';
  static const paragraphs = [
    'Last spring, Brookside Library started lending bicycles as well as books. '
        'A local repair club checked twelve donated bicycles before the launch. '
        'Residents aged sixteen and over can borrow a bicycle for up to three '
        'days. They need a library card, but they do not have to pay a deposit.',
    'Borrowers collect bicycles from a shed behind the library between 10 a.m. '
        'and 4 p.m. on Fridays or Saturdays. If the library is closed when a '
        'bicycle is due, borrowers can lock it to the blue rail beside the shed. '
        'They then put the key in a small box marked “Returns”.',
    'The repair club runs a free workshop on the first Saturday of each month. '
        'The workshop used to be held outside, but it moved to the library hall '
        'because rain often interrupted the sessions. People can attend the '
        'workshop even if they have never borrowed a bicycle.',
  ];

  static const questions = <ReadingOriginalQuestion>[
    ReadingOriginalQuestion(
      text: 'How many bicycles did the repair club check before the launch?',
      options: ['Three', 'Twelve', 'Sixteen'],
      correct: 1,
      explanation: 'Đoạn 1: “checked twelve donated bicycles”. Đáp án là 12.',
    ),
    ReadingOriginalQuestion(
      text: 'What do borrowers put in the “Returns” box?',
      options: ['Their library card', 'A deposit', 'The bicycle key'],
      correct: 2,
      explanation: 'Đoạn 2: Người mượn bỏ chìa khóa vào hộp “Returns”.',
    ),
    ReadingOriginalQuestion(
      text: 'Why did the workshop move to the library hall?',
      options: [
        'Rain interrupted outdoor sessions.',
        'The repair club needed more bicycles.',
        'The library shed closed on Saturdays.',
      ],
      correct: 0,
      explanation: 'Đoạn 3: Mưa thường làm gián đoạn các buổi ngoài trời.',
    ),
    ReadingOriginalQuestion(
      text: 'Borrowers must pay a deposit before taking a bicycle.',
      options: ReadingOriginalQuestion.factOptions,
      fact: true,
      correct: 1,
      explanation: 'Đoạn 1: “they do not have to pay a deposit” trái với câu hỏi.',
    ),
    ReadingOriginalQuestion(
      text: 'People who have never borrowed a bicycle may attend the workshop.',
      options: ReadingOriginalQuestion.factOptions,
      fact: true,
      correct: 0,
      explanation: 'Đoạn 3 nói rõ người chưa từng mượn xe vẫn có thể tham gia.',
    ),
    ReadingOriginalQuestion(
      text: 'The workshop teaches people how to repair bicycle brakes.',
      options: ReadingOriginalQuestion.factOptions,
      fact: true,
      correct: 2,
      explanation: 'Đoạn 3 nói về lịch, địa điểm và người có thể tham gia, '
          'nhưng không nói buổi học có hướng dẫn sửa phanh hay không.',
    ),
  ];
}

class ReadingOriginalQuestion {
  const ReadingOriginalQuestion({
    required this.text,
    required this.options,
    required this.correct,
    required this.explanation,
    this.part = 0,
    this.fact = false,
  });

  static const factOptions = ['Đúng', 'Sai', 'Không có thông tin'];

  final String text;
  final List<String> options;
  final int correct;
  final String explanation;
  final int part;
  final bool fact;
}

/// Original StudyDeck extended reading, independent from imported exam keys.
/// All answers refer to these newly authored passages; never an IELTS band.
abstract final class ReadingOriginalExtended {
  static const title = 'Luyện đọc StudyDeck · 40 câu';
  static const titles = <String>[
    'A repair market for small appliances',
    'Mapping the trees of Millbank',
    'The travelling science boxes',
  ];
  static const passages = <List<String>>[
    [
      'Six years ago, residents of Northfield began a monthly repair market in a disused bus depot. The market now operates on the second Sunday of each month, except in August. Residents may bring one small household appliance, such as a lamp or kettle. Large appliances cannot be accepted because they require lifting equipment.',
      'Visitors book a thirty-minute appointment online. They pay no fee, but they may bring spare parts or give a voluntary donation. Each repair station has two volunteers: one inspects the item, and the other records the fault and explains the steps to the visitor. If the item cannot be made safe, it is returned to its owner with a written explanation. The volunteers never sell repaired appliances.',
      'The council tested a Saturday market last year, but fewer volunteers were available. It therefore retained the Sunday schedule. A recent survey of eighty visitors found that fifty-six brought an item which was working again when they left. The survey did not ask whether those items still worked six months later. The depot is heated with portable heaters in winter, so events are cancelled if there is a power cut.',
      'Next spring the organisers plan to offer three introductory workshops. Each workshop will concentrate on a different subject: electrical safety, basic sewing, or tool maintenance. Workshops will take place in the library rather than the depot, and participants will be asked to reserve a seat.',
    ],
    [
      'In 2022, Millbank created an open map of its street trees. A team of students first recorded the location of each tree and added a photograph. They avoided identifying species from photographs alone. Instead, they collected leaf samples where this was safe and asked a botanist to check uncertain identifications. The first map covered only the eastern neighbourhoods.',
      'The map was extended westward the following year. Volunteers used a phone application that stored observations even without a network connection. The records were uploaded at the end of each day. A repeated tree number was treated as a possible duplicate, but a team member checked the two locations before removing either record. This was important because some neighbouring trees looked almost identical.',
      'Millbank has planted additional trees near two primary schools. The schools were chosen because their playgrounds had little shade in summer. To measure change, teachers recorded the temperature in shaded and unshaded areas every Friday afternoon during June. The planting project has not yet measured air pollution or the number of birds visiting the schools.',
      'City engineers also use the tree map to schedule inspections. The inspection order depends on reports of broken branches and the distance from busy pavements, not on tree age alone. Residents can submit a report through the map, but only an engineer may mark a reported problem as resolved. The council is considering adding a tool to display the amount of shade expected at different times of day.',
    ],
    [
      'Several villages in the Longwater valley are too far from the regional science centre for frequent school visits. In September, the centre launched a lending service called Science Boxes. Each box contains equipment for one classroom investigation, written instructions, and a checklist for teachers. Schools borrow a box for two weeks and return it through the same delivery driver who brings the next box.',
      'The centre started with twelve boxes, covering water filtration, plant growth, sound, and simple machines. Three schools trialled the first delivery route. In the sound box, pupils use paper cups and strings to test how the length and tightness of a string affect vibrations. The equipment is chosen so ordinary replacement items can be bought locally. The instructions require teachers to supervise every experiment involving water.',
      'After the trial, teachers asked for a short video to demonstrate how to pack the materials. The centre recorded one video for each box and printed a QR code on the checklist. It did not replace the written instructions with videos. A school must check every item before returning the box, and it should report a damaged item rather than try to repair it. The centre cleans the equipment between loans.',
      'To decide how many more boxes to make, the centre collected booking logs for the first eight weeks. Water filtration was requested most often; simple machines was requested least. This did not mean that pupils liked simple machines less, because the logs recorded bookings by teachers rather than pupil opinions. In the next term, the centre plans to add two investigations involving weather observations. It has not yet decided whether to lend these new boxes during the school holidays.',
    ],
  ];
  static const questions = <ReadingOriginalQuestion>[
    ReadingOriginalQuestion(
      text: 'When is the usual repair market held?',
      options: ['The first Saturday of each month', 'The second Sunday of each month', 'Every Sunday in August'],
      correct: 1,
      explanation: 'Đoạn 1: chợ tổ chức vào Chủ nhật thứ hai mỗi tháng, trừ tháng Tám.',
      part: 0,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'Which item may a visitor bring?',
      options: ['A refrigerator', 'A washing machine', 'A lamp'],
      correct: 2,
      explanation: 'Đoạn 1 lấy đèn và ấm đun nước làm ví dụ đồ gia dụng nhỏ được nhận.',
      part: 0,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'How long is each appointment?',
      options: ['Thirty minutes', 'An hour', 'Two hours'],
      correct: 0,
      explanation: 'Đoạn 2: khách đặt lịch ba mươi phút.',
      part: 0,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'Visitors must pay before a repair can begin.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 1,
      explanation: 'Đoạn 2: không thu phí, chỉ nhận đóng góp tự nguyện.',
      part: 0,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'Two volunteers work at each repair station.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 0,
      explanation: 'Đoạn 2 nêu rõ mỗi trạm sửa có hai tình nguyện viên.',
      part: 0,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'The volunteers provide free replacement parts for every appliance.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 2,
      explanation: 'Đoạn 2 cho biết khách có thể đem phụ tùng; không xác nhận phụ tùng miễn phí cho mọi máy.',
      part: 0,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'What happens if an item cannot be made safe?',
      options: ['It is sold at the market.', 'It is returned with a written explanation.', 'It is stored until the next event.'],
      correct: 1,
      explanation: 'Đoạn 2: trả lại đồ cùng lời giải thích bằng văn bản.',
      part: 0,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'Why did the organisers retain Sunday events?',
      options: ['Fewer volunteers were available on Saturdays.', 'The depot was closed on Saturdays.', 'Visitors refused to travel on Saturdays.'],
      correct: 0,
      explanation: 'Đoạn 3: thử ngày thứ Bảy nhưng ít tình nguyện viên hơn.',
      part: 0,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'How many surveyed visitors left with an item working again?',
      options: ['Eighty', 'Thirty', 'Fifty-six'],
      correct: 2,
      explanation: 'Đoạn 3: 56 trong số 80 người được khảo sát.',
      part: 0,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'The survey checked whether repairs lasted six months.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 1,
      explanation: 'Đoạn 3: khảo sát không hỏi đồ còn hoạt động sau 6 tháng hay không.',
      part: 0,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'Winter events may be cancelled when electricity fails.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 0,
      explanation: 'Đoạn 3: do dùng máy sưởi điện, sự kiện bị hủy khi mất điện.',
      part: 0,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'The workshops will be held at the bus depot.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 1,
      explanation: 'Đoạn 4: hội thảo ở thư viện thay vì nhà xe.',
      part: 0,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'The electrical safety workshop is free to attend.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 2,
      explanation: 'Đoạn 4 nêu chủ đề, nơi tổ chức và đặt chỗ, không nêu giá.',
      part: 0,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'What did students add to the first tree records?',
      options: ['A photograph', 'The cost of the tree', 'A bird count'],
      correct: 0,
      explanation: 'Đoạn 1: mỗi vị trí cây kèm ảnh.',
      part: 1,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'Students identified every species from its photograph alone.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 1,
      explanation: 'Đoạn 1: sinh viên tránh chỉ dựa vào ảnh để phân loại.',
      part: 1,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'A botanist helped check uncertain species identifications.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 0,
      explanation: 'Đoạn 1 nêu nhà thực vật học kiểm tra các trường hợp chưa chắc chắn.',
      part: 1,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'Which part of Millbank did the first map cover?',
      options: ['Only the west', 'The entire city', 'Only the east'],
      correct: 2,
      explanation: 'Đoạn 1: bản đồ đầu tiên chỉ bao phủ khu phía đông.',
      part: 1,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'The phone application required a constant network connection.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 1,
      explanation: 'Đoạn 2: ứng dụng vẫn lưu dữ liệu khi không có mạng.',
      part: 1,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'When were the observations uploaded?',
      options: ['At the end of each day', 'Before each tree was photographed', 'At the end of the year'],
      correct: 0,
      explanation: 'Đoạn 2: tải dữ liệu lên cuối mỗi ngày.',
      part: 1,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'Why did a team member check two locations before deleting a possible duplicate?',
      options: ['Some nearby trees looked very similar.', 'The application could not take photographs.', 'The botanist was away.'],
      correct: 0,
      explanation: 'Đoạn 2: có những cây cạnh nhau gần như giống hệt.',
      part: 1,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'The schools were selected because their classrooms were small.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 1,
      explanation: 'Đoạn 3: trường được chọn vì sân chơi ít bóng mát vào mùa hè.',
      part: 1,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'When did teachers record temperatures?',
      options: ['Every morning in July', 'Every Friday afternoon in June', 'Once at the end of June'],
      correct: 1,
      explanation: 'Đoạn 3: vào chiều thứ Sáu trong tháng Sáu.',
      part: 1,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'The planting project has measured changes in bird visits.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 1,
      explanation: 'Đoạn 3: dự án chưa đo số chim đến trường.',
      part: 1,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'All the new trees at the schools are maple trees.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 2,
      explanation: 'Đoạn 3 cho biết vị trí và lý do trồng, không nêu loài cây.',
      part: 1,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'Who can mark a reported problem as resolved?',
      options: ['Any resident', 'A school teacher', 'An engineer'],
      correct: 2,
      explanation: 'Đoạn 4: chỉ kỹ sư mới có quyền đánh dấu đã xử lý.',
      part: 1,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'The council has already launched the proposed shade-display tool.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 1,
      explanation: 'Đoạn 4: hội đồng mới đang xem xét bổ sung công cụ.',
      part: 1,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'Why was the lending service created?',
      options: ['Some villages were too far from the centre.', 'The centre stopped admitting school groups.', 'Schools could not hire science teachers.'],
      correct: 0,
      explanation: 'Đoạn 1: một số làng quá xa trung tâm để đến thăm thường xuyên.',
      part: 2,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'How long does a school borrow a box?',
      options: ['One week', 'Two weeks', 'A month'],
      correct: 1,
      explanation: 'Đoạn 1: mượn trong hai tuần.',
      part: 2,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'The delivery driver brings new boxes and collects used ones.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 0,
      explanation: 'Đoạn 1: hộp được trả qua cùng tài xế đem hộp tiếp theo.',
      part: 2,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'How many boxes were available at the beginning?',
      options: ['Three', 'Four', 'Twelve'],
      correct: 2,
      explanation: 'Đoạn 2: ban đầu có 12 hộp.',
      part: 2,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'Which material is used in the sound investigation?',
      options: ['Paper cups and strings', 'Glass bottles and sand', 'Wooden wheels and magnets'],
      correct: 0,
      explanation: 'Đoạn 2: cốc giấy và dây được dùng để thử độ rung.',
      part: 2,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'The equipment was chosen so that ordinary replacement items could be bought locally.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 0,
      explanation: 'Đoạn 2 nêu tiêu chí lựa chọn thiết bị như vậy.',
      part: 2,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'Pupils are allowed to carry out water experiments without teacher supervision.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 1,
      explanation: 'Đoạn 2: giáo viên phải giám sát mọi thí nghiệm liên quan đến nước.',
      part: 2,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'The first three schools were all in the same village.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 2,
      explanation: 'Đoạn 2 nhắc ba trường thử tuyến, không cho biết chúng nằm cùng làng hay không.',
      part: 2,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'Why were the short videos made?',
      options: ['To replace all written instructions', 'To show how to pack the materials', 'To teach pupils the answers'],
      correct: 1,
      explanation: 'Đoạn 3: giáo viên xin video ngắn minh họa cách đóng gói.',
      part: 2,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'What should a school do if an item is damaged?',
      options: ['Report the item', 'Attempt its own repair', 'Keep the entire box'],
      correct: 0,
      explanation: 'Đoạn 3: báo đồ hỏng thay vì tự sửa.',
      part: 2,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'The centre cleans equipment between loans.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 0,
      explanation: 'Đoạn 3 nêu rõ trung tâm vệ sinh thiết bị giữa các lượt cho mượn.',
      part: 2,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'Which topic had the highest number of requests?',
      options: ['Plant growth', 'Simple machines', 'Water filtration'],
      correct: 2,
      explanation: 'Đoạn 4: lọc nước được đặt nhiều nhất.',
      part: 2,
      fact: false,
    ),
    ReadingOriginalQuestion(
      text: 'The booking logs measured pupils\' preferences directly.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 1,
      explanation: 'Đoạn 4: dữ liệu là lượt đặt của giáo viên, không phải ý kiến học sinh.',
      part: 2,
      fact: true,
    ),
    ReadingOriginalQuestion(
      text: 'The new weather boxes will definitely be lent during school holidays.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 1,
      explanation: 'Đoạn 4: trung tâm chưa quyết định cho mượn trong kỳ nghỉ.',
      part: 2,
      fact: true,
    ),
  ];
}
