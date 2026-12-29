///|
fn evaluate_model(operation : String, input : Json) -> Json raise {
  match operation {
    "input" => model_input(input)
    "archive" => model_archive(input)
    "marks" => model_marks(input)
    "grid" => offset_grid(input)
    "review" => offset_review(input)
    "defaults" => offset_defaults(input)
    "spans" => model_spans(input)
    _ => raise Failure("未知的 Studio 请求")
  }
}

///|
/// Only compact metadata crosses this synchronous boundary. Flight samples,
/// file contents and full reports stay in JavaScript or the WasmGC worker.
#export_name("studio")
pub fn studio(operation : String, payload : String) -> String {
  let value = evaluate_model(operation, @json.parse(payload)) catch {
    Failure(message) =>
      return Json::object({ "error": @json.to_json(message) }).stringify()
    err =>
      return Json::object({ "error": @json.to_json(err.to_string()) }).stringify()
  }
  Json::object({ "value": value }).stringify()
}
