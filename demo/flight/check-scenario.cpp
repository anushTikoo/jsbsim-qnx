#include <algorithm>
#include <array>
#include <cmath>
#include <exception>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <limits>
#include <sstream>
#include <string>
#include <vector>

#include "controller-protocol.h"
#include "input_output/FGLog.h"
#include "input_output/FGXMLParse.h"
#include "input_output/string_utilities.h"
#include "simgear/io/iostreams/sgstream.hxx"
#include "simgear/misc/sg_path.hxx"

namespace {

int report(const std::string& message, int line = 0) {
    if (line > 0) std::cerr << "Line " << line << " — ";
    std::cerr << message << '\n';
    return 1;
}

constexpr double time_tolerance = 1e-6;
const std::vector<std::string> flight_columns = {
    "Time", "throttle_norm", "airspeed_kt", "agl_ft", "climb_ft_s",
    "roll_deg", "pitch_deg", "heading_deg",
};
const std::vector<std::string> controller_columns = {
    "step", "time_s", "airspeed_kt", "altitude_ft", "latitude_deg", "longitude_deg",
    "roll_deg", "pitch_deg", "heading_deg",
};

enum class Comparison { gt, ge, lt, le };

struct Check {
    std::string metric;
    size_t column;
    Comparison op;
    double threshold;
    double start;
    double end;
    bool has_start = false;
    bool has_end = false;
    double worst = std::numeric_limits<double>::quiet_NaN();
    double worst_time = 0;

    bool minimum() const { return op == Comparison::gt || op == Comparison::ge; }

    void sample(double time, double value) {
        if (time < start - time_tolerance || time > end + time_tolerance) return;
        has_start |= std::abs(time - start) <= time_tolerance;
        has_end |= std::abs(time - end) <= time_tolerance;
        if (std::isnan(worst) || (minimum() ? value < worst : value > worst)) {
            worst = value;
            worst_time = time;
        }
    }

    bool passes() const {
        switch (op) {
        case Comparison::gt: return worst > threshold;
        case Comparison::ge: return worst >= threshold;
        case Comparison::lt: return worst < threshold;
        case Comparison::le: return worst <= threshold;
        }
        return false;
    }
};

double read_number(JSBSim::Element& element, const char* attribute) {
    auto value = element.GetAttributeValue(attribute);
    try {
        return JSBSim::atof_locale_c(JSBSim::trim(value));
    } catch (const JSBSim::InvalidNumber&) {
        return std::numeric_limits<double>::quiet_NaN();
    }
}

int read_checks(JSBSim::Element& root, const std::vector<std::string>& columns,
                std::vector<Check>& checks) {
    if (root.GetName() != "requirements" || root.GetNumElements() == 0)
        return report("Use a <requirements> root with at least one <check>.", root.GetLineNumber());
    for (unsigned int i = 0; i < root.GetNumElements(); ++i) {
        auto& item = *root.GetElement(i);
        const int line = item.GetLineNumber();
        if (item.GetName() != "check" || item.GetNumElements() || item.GetNumDataLines())
            return report("Use an empty <check> element with attributes.", line);
        auto metric = item.GetAttributeValue("metric");
        const auto column = std::find(columns.begin(), columns.end(), metric);
        if (column == columns.end())
            return report("Unknown metric '" + metric + "'. Use a column from the selected CSV format.", line);
        const auto op = item.GetAttributeValue("op");
        Comparison comparison;
        if (op == "gt") comparison = Comparison::gt;
        else if (op == "ge") comparison = Comparison::ge;
        else if (op == "lt") comparison = Comparison::lt;
        else if (op == "le") comparison = Comparison::le;
        else return report("Set op to gt, ge, lt, or le.", line);
        const double threshold = read_number(item, "value");
        if (!std::isfinite(threshold)) return report("Set value to a finite number.", line);
        const bool point = item.HasAttribute("at");
        if (point && (item.HasAttribute("from") || item.HasAttribute("through")))
            return report("Use at for one sample or from and through for a time window.", line);
        const double start = read_number(item, point ? "at" : "from");
        const double end = point ? start : read_number(item, "through");
        if (!std::isfinite(start) || !std::isfinite(end) || start < 0 || end < start)
            return report("Set at to a nonnegative time, or set from and through in time order.", line);
        checks.push_back({metric, static_cast<size_t>(column - columns.begin()), comparison,
                          threshold, start, end});
    }
    return 0;
}

int incomplete(const std::string& detail) {
    std::cout << "Incomplete — " << detail << '\n';
    return 4;
}

int verdict(const std::vector<Check>& checks, double last_time) {
    size_t passed = 0;
    for (const auto& check : checks) {
        if (!check.has_start || !check.has_end) {
            const double missing = !check.has_start ? check.start : check.end;
            std::ostringstream message;
            message << "No recorded sample for " << check.metric << " at " << missing << " s.";
            if (missing > last_time + time_tolerance)
                message << " The recording ends at " << last_time << " s.";
            else
                message << " Use a time that aligns with the recording interval.";
            return incomplete(message.str());
        }
        passed += check.passes();
    }
    const bool all_passed = passed == checks.size();
    std::cout << (all_passed ? "PASS" : "FAIL") << " — " << passed << " of " << checks.size()
              << " requirements passed.\n";
    constexpr const char* operators[] = {">", ">=", "<", "<="};
    std::cout << std::setprecision(10);
    for (const auto& check : checks) {
        std::cout << (check.passes() ? "PASS" : "FAIL") << " | " << check.metric
                  << " at " << check.worst_time << " s: " << check.worst
                  << " (required " << operators[static_cast<int>(check.op)]
                  << ' ' << check.threshold;
        if (check.start != check.end)
            std::cout << " throughout " << check.start << "–" << check.end << " s";
        std::cout << ")\n";
    }
    return all_passed ? 0 : 3;
}

bool read_header(std::istream& csv, const std::vector<std::string>& columns) {
    std::string expected = columns.front();
    for (size_t i = 1; i < columns.size(); ++i) expected += ',' + columns[i];
    std::string line;
    return std::getline(csv, line) && line == expected;
}

bool read_row(const std::string& line, size_t count, std::array<double, 9>& values) {
    std::istringstream fields(line);
    try {
        for (size_t i = 0; i < count; ++i) {
            std::string field;
            if (!std::getline(fields, field, ',')) return false;
            values[i] = JSBSim::atof_locale_c(field);
            if (!std::isfinite(values[i])) return false;
        }
    } catch (const JSBSim::InvalidNumber&) {
        return false;
    }
    return fields.eof();
}

int evaluate_controller(const std::string& directory, std::vector<Check>& checks) {
    std::ifstream marker(directory + "/closed-step.txt");
    double final_step;
    std::string extra;
    if (!(marker >> final_step) || !std::isfinite(final_step) || final_step < 0 || marker >> extra)
        return incomplete("The controller session has no clean-close record. Run it again and close the session.");
    std::ifstream csv(directory + "/controller.csv");
    if (!read_header(csv, controller_columns))
        return incomplete("The controller CSV is missing or has unexpected columns.");
    std::string line;
    double step = 0;
    while (std::getline(csv, line)) {
        std::array<double, 9> values;
        if (!read_row(line, controller_columns.size(), values) ||
            values[0] != step || std::abs(values[1] - step / flight::steps_per_second) > time_tolerance) {
            return incomplete("The controller CSV has an invalid row, step, or timestamp.");
        }
        for (auto& check : checks) check.sample(values[1], values[check.column]);
        ++step;
    }
    if (csv.bad() || step == 0 || step - 1 != final_step)
        return incomplete("The controller CSV does not cover the entire closed session.");
    return verdict(checks, (step - 1) / flight::steps_per_second);
}

int check_script(JSBSim::Element& root) {
    if (root.GetName() != "runscript")
        return report("Expected <runscript> as the root element. Found <" + root.GetName() + ">.",
                      root.GetLineNumber());
    auto* run = root.FindElement("run");
    if (!run) return report("Add a <run> element inside <runscript>.", root.GetLineNumber());

    const double start = run->HasAttribute("start") ? read_number(*run, "start") : 0.0;
    const double end = read_number(*run, "end");
    const double step = read_number(*run, "dt");
    const int line = run->GetLineNumber();
    if (!std::isfinite(start)) return report("Set <run> start to a number.", line);
    if (!std::isfinite(end) || end < start)
        return report("Set <run> end to a number at or after start.", line);
    if (!std::isfinite(step) || step <= 0.0)
        return report("Set <run> dt to a positive number of seconds.", line);

    auto* use = root.FindElement("use");
    if (!use) return report("Add a <use> element inside <runscript>.", root.GetLineNumber());
    for (const char* attribute : {"aircraft", "initialize"}) {
        auto value = use->GetAttributeValue(attribute);
        if (JSBSim::trim(value).empty())
            return report("Set the " + std::string(attribute) + " attribute on <use>.",
                          use->GetLineNumber());
    }
    return 0;
}

int evaluate(JSBSim::Element& root, const char* path, bool require_climb,
             std::vector<Check>* checks = nullptr) {
    auto* run = root.FindElement("run");
    const double start = run->HasAttribute("start") ? read_number(*run, "start") : 0.0;
    const double end = read_number(*run, "end");
    const double step = read_number(*run, "dt");
    constexpr double check_time = 16;
    constexpr double tolerance = 1e-6;
    const double period = step * std::max(1.0, std::floor(0.5 + 0.1 / step));
    if (require_climb && (std::abs(start) > tolerance || std::abs(end - check_time) > tolerance)) {
        std::cout << "Incomplete — The climb check requires a scenario running from 0 to 16 s.\n";
        return 4;
    }

    std::ifstream csv(path);
    std::string line;
    if (!read_header(csv, flight_columns))
        return incomplete("The measurements file is missing or has unexpected columns. "
                          "Check Console for simulation errors, then rerun the scenario.");

    bool first = true;
    double previous = start;
    double climb = std::numeric_limits<double>::quiet_NaN();
    while (std::getline(csv, line)) {
        std::array<double, 9> values;
        if (!read_row(line, flight_columns.size(), values))
            return incomplete("A measurement row is missing a valid number or has unexpected columns.");
        const double time = values[0];
        if (first ? std::abs(time - start) > (require_climb ? tolerance : period + tolerance)
                   : time <= previous || time - previous > period + tolerance) {
            std::cout << "Incomplete — The measurements have a time gap or unexpected columns. "
                         "Check Measurements CSV before rerunning.\n";
            return 4;
        }
        if (std::abs(time - check_time) <= tolerance) climb = values[4] * 60;
        if (checks)
            for (auto& check : *checks) check.sample(time, values[check.column]);
        previous = time;
        first = false;
    }
    if (csv.bad() || first || previous + period + tolerance < end ||
        (require_climb && !std::isfinite(climb))) {
        std::cout << (require_climb
            ? "Incomplete — The climb check needs measurements from 0 through 16 s. "
              "Let the scenario run to the end and check Console if it stops early.\n"
            : "Incomplete — The measurements ended before the scenario finished. "
              "Check Console for the cause.\n");
        return 4;
    }
    if (checks) return verdict(*checks, previous);
    if (!require_climb) {
        std::cout << "Complete — Measurements recorded through " << previous << " s.\n";
        return 0;
    }
    std::cout << (climb > 0 ? "PASS" : "FAIL") << " — At 16 s, the aircraft was ";
    if (climb == 0.0) {
        std::cout << "flying level at 0 ft/min.";
    } else {
        std::cout << (climb > 0 ? "climbing" : "descending") << " at "
                  << std::fixed << std::setprecision(1) << std::abs(climb) << " ft/min.";
    }
    std::cout << " This check requires the aircraft to still be climbing at 16 s.\n";
    return climb > 0 ? 0 : 3;
}

template <typename Callback>
int read_xml(const char* filename, Callback handle) {
    const auto path = SGPath::fromLocal8Bit(filename);
    auto extension = path.extension();
    if (JSBSim::to_lower(extension) != "xml") return report("Choose a file with an .xml extension.");
    if (!path.isFile()) return report("Cannot open the selected XML file.");
    sg_ifstream file(path);
    if (!file.is_open()) return report("Cannot read the selected XML file.");

    try {
        JSBSim::FGXMLParse parser;
        readXML(file, parser, path.file());
        auto* root = parser.GetDocument();
        if (!root) return report("The XML file is empty.");
        return handle(*root);
    } catch (const JSBSim::LogException&) {
        return 1;
    } catch (const std::exception& error) {
        return report(error.what());
    }
}

int custom_requirements(int argc, char* argv[]) {
    const std::string format = argc >= 3 ? argv[2] : "";
    const bool controller = format == "controller";
    if ((format != "flight" && !controller) ||
        (argc != 4 && argc != (controller ? 5 : 6))) {
        report("Usage: JSBSim-check-scenario --requirements flight SPEC.xml [SCENARIO.xml MEASUREMENTS.csv]\n"
               "       JSBSim-check-scenario --requirements controller SPEC.xml [CONTROLLER_RESULTS_DIR]");
        return 2;
    }
    std::vector<Check> checks;
    if (read_xml(argv[3], [&](auto& root) {
        return read_checks(root, controller ? controller_columns : flight_columns, checks);
    }) != 0) return 2;
    if (argc == 4) return 0;
    if (controller) return evaluate_controller(argv[4], checks);
    const int status = read_xml(argv[4], [&](auto& root) {
        if (check_script(root) != 0) return 1;
        return evaluate(root, argv[5], false, &checks);
    });
    return status == 1 ? 2 : status;
}

}

int main(int argc, char* argv[]) {
    if (argc > 1 && std::string(argv[1]) == "--requirements") return custom_requirements(argc, argv);
    const bool require_climb = argc == 4 && std::string(argv[3]) == "--require-climb";
    if (argc != 2 && argc != 3 && !require_climb)
        return report("Usage: JSBSim-check-scenario SCENARIO.xml [MEASUREMENTS.csv [--require-climb]]");
    return read_xml(argv[1], [&](auto& root) {
        const int status = check_script(root);
        return status != 0 || argc == 2 ? status : evaluate(root, argv[2], require_climb);
    });
}
