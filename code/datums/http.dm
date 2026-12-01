/datum/http_request
	var/id
	var/in_progress = FALSE

	var/method
	var/body
	var/headers
	var/url
	/// If present response body will be saved to this file.
	var/output_file

	var/_raw_response

/// Sets the method, url, body, headers and optional output_file for this request.
/datum/http_request/proc/prepare(method, url, body = "", list/headers, output_file)
	if (!length(headers))
		headers = ""
	else
		headers = json_encode(headers)

	src.method = method
	src.url = url
	src.body = body
	src.headers = headers
	src.output_file = output_file

/// Runs the request and waits for the response.
/datum/http_request/proc/execute_blocking()
	_raw_response = rustg_http_request_blocking(method, url, body, headers, build_options())

/// Starts the request in the background. Crashes if the request was already used.
/datum/http_request/proc/begin_async()
	if (in_progress)
		CRASH("Attempted to re-use a request object.")

	id = rustg_http_request_async(method, url, body, headers, build_options())

	if (isnull(text2num(id)))
		stack_trace("Proc error: [id]")
		_raw_response = "Proc error: [id]"
	else
		in_progress = TRUE

/// Returns the encoded options for the request, such as the output file, or null.
/datum/http_request/proc/build_options()
	if(output_file)
		return json_encode(list("output_filename"=output_file,"body_filename"=null))
	return null

/// Returns TRUE when the background request has finished.
/datum/http_request/proc/is_complete()
	if (isnull(id))
		return TRUE

	if (!in_progress)
		return TRUE

	var/r = rustg_http_check_request(id)

	if (r == RUSTG_JOB_NO_RESULTS_YET)
		return FALSE
	else
		_raw_response = r
		in_progress = FALSE
		return TRUE

/// Returns the response of this request as an http_response datum.
/datum/http_request/proc/into_response()
	var/datum/http_response/R = new()

	try
		var/list/L = json_decode(_raw_response)
		R.headers = L["headers"]
		R.body = L["body"]
		R.status_code = L["status_code"]
	catch
		R.error = _raw_response
		// rust_g 4.0+ (ureq) turns a 4xx/5xx answer into an error ending in
		// "status code NNN" and drops its body. Keep the status for callers.
		if (istext(_raw_response))
			var/regex/status = regex(@"status code (\d{3})$")
			if (status.Find(_raw_response))
				R.status_code = text2num(status.group[1])

	return R

/datum/http_response
	var/body
	var/list/headers
	var/status_code

	var/error
