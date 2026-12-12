"""Export bilingual content for the lecturer; never changes approval status."""
import csv
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def main():
    topics = json.loads((ROOT / 'assets/data/ielts_open_topics.json').read_text(encoding='utf8'))
    path = ROOT / 'IELTS_CHO_GIANG_VIEN_DUYET.csv'
    columns = ['Chủ đề', 'ID', 'Từ', 'Từ loại', 'Nghĩa Việt', 'Định nghĩa Anh', 'Định nghĩa Việt', 'Ví dụ Anh', 'Ví dụ Việt', 'Collocations Anh', 'Collocations Việt', 'Nguồn', 'ID nguồn', 'Trạng thái', 'Điểm cần kiểm tra', 'Góp ý giảng viên']
    with path.open('w', encoding='utf-8-sig', newline='') as stream:
        writer = csv.writer(stream)
        writer.writerow(columns)
        for topic in topics:
            for word in topic['words']:
                writer.writerow([topic['title'], word['id'], word['title'], word['part_of_speech'], word.get('viword', ''), word['description'], word.get('videscription', ''), word['example'], word.get('example_vi', ''), ' | '.join(word['collocations']), ' | '.join(word.get('collocations_vi', [])), word['source_id'], word['source_entry_id'], word['review_status'], word.get('review_notes', ''), ''])
    print(path.name)


if __name__ == '__main__':
    main()
