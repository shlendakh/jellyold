import UIKit

final class SettingsVC: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let tableView = UITableView(frame: .zero, style: .grouped)
    private var style = SubtitleStyle.load()
    private let preview = SubtitleOverlayView()
    private let titles = ["Size", "Font", "Bold", "Background", "Shadow", "Outline"]
    private let choices = [["Small", "Medium", "Large"],
                           ["System", "Noto Sans", "Noto Serif", "Noto Sans Mono"],
                           [], ["Off", "25%", "50%", "75%", "100%"],
                           ["Off", "Low", "Medium", "High"], ["Off", "Low", "Medium", "High"]]

    init() { super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Settings"
        tableView.frame = view.bounds
        tableView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        tableView.dataSource = self
        tableView.delegate = self
        view.addSubview(tableView)
        tableView.backgroundColor = UIColor(red: 0.10, green: 0.10, blue: 0.14, alpha: 1)
        tableView.separatorColor = UIColor(white: 0.25, alpha: 1)
        tableView.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: MiniPlayerBar.barHeight, right: 0)
        preview.text = "The quick brown fox\njumps over the lazy dog"
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        style = SubtitleStyle.load()
        preview.updateStyle(style)
        tableView.reloadData()
    }

    func numberOfSections(in tableView: UITableView) -> Int { return 1 }
    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { return "Subtitles" }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { return titles.count + 1 }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return indexPath.row == 0 ? 130 : 44
    }

    private func selected(_ row: Int) -> Int {
        switch row {
        case 0: return style.size
        case 1: return style.font
        case 3: return style.background
        case 4: return style.shadow
        default: return style.outline
        }
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.row == 0 {
            return SubtitlePreviewCell(preview: preview)
        }
        let row = indexPath.row - 1
        let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
        cell.backgroundColor = UIColor(red: 0.17, green: 0.17, blue: 0.22, alpha: 1)
        cell.textLabel?.text = titles[row]
        cell.textLabel?.textColor = .white
        cell.detailTextLabel?.textColor = UIColor(white: 0.7, alpha: 1)
        if row == 2 {
            let toggle = UISwitch()
            toggle.isOn = style.bold
            toggle.addTarget(self, action: #selector(boldChanged(_:)), for: .valueChanged)
            cell.accessoryView = toggle
            cell.selectionStyle = .none
        } else {
            cell.detailTextLabel?.text = choices[row][selected(row)]
            cell.accessoryType = .disclosureIndicator
        }
        return cell
    }

    @objc private func boldChanged(_ sender: UISwitch) {
        style.bold = sender.isOn
        changed()
    }

    private func changed() {
        style.save()
        preview.updateStyle(style)
        tableView.reloadData()
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard indexPath.row > 0 else { return }
        let row = indexPath.row - 1
        guard row != 2 else { return }
        let picker = SubtitleOptionVC(title: titles[row], options: choices[row], selected: selected(row)) { [weak self] value in
            guard let self = self else { return }
            switch row {
            case 0: self.style.size = value
            case 1: self.style.font = value
            case 3: self.style.background = value
            case 4: self.style.shadow = value
            case 5: self.style.outline = value
            default: break
            }
            self.changed()
        }
        navigationController?.pushViewController(picker, animated: true)
    }
}

// Grouped tables may give cells a different width from the table, and may resize
// them after creation. Size the preview from the final content bounds each time.
private final class SubtitlePreviewCell: UITableViewCell {
    private let preview: SubtitleOverlayView

    init(preview: SubtitleOverlayView) {
        self.preview = preview
        super.init(style: .default, reuseIdentifier: nil)
        backgroundColor = UIColor(white: 0.25, alpha: 1)
        selectionStyle = .none
        preview.autoresizingMask = []
        contentView.addSubview(preview)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        preview.frame = contentView.bounds
    }
}

private final class SubtitleOptionVC: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let tableView = UITableView(frame: .zero, style: .grouped)
    private let options: [String]
    private var selected: Int
    private let select: (Int) -> Void
    private let preview = SubtitleOverlayView()

    init(title: String, options: [String], selected: Int, select: @escaping (Int) -> Void) {
        self.options = options
        self.selected = selected
        self.select = select
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.frame = view.bounds
        tableView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        tableView.dataSource = self
        tableView.delegate = self
        view.addSubview(tableView)
        tableView.backgroundColor = UIColor(red: 0.10, green: 0.10, blue: 0.14, alpha: 1)
        tableView.separatorColor = UIColor(white: 0.25, alpha: 1)
        tableView.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: MiniPlayerBar.barHeight, right: 0)
        let header = UIView(frame: CGRect(x: 0, y: 0, width: view.bounds.width, height: 130))
        header.backgroundColor = UIColor(white: 0.25, alpha: 1)
        preview.frame = header.bounds
        preview.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        preview.text = "The quick brown fox\njumps over the lazy dog"
        header.addSubview(preview)
        tableView.tableHeaderView = header
    }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { return options.count }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.backgroundColor = UIColor(red: 0.17, green: 0.17, blue: 0.22, alpha: 1)
        cell.textLabel?.textColor = .white
        cell.textLabel?.text = options[indexPath.row]
        cell.accessoryType = indexPath.row == selected ? .checkmark : .none
        return cell
    }
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        selected = indexPath.row
        select(indexPath.row)
        preview.updateStyle(SubtitleStyle.load())
        tableView.reloadData()
    }
}
