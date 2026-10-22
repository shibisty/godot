/**************************************************************************/
/*  streamline.cpp                                                        */
/**************************************************************************/
/*                         This file is part of:                          */
/*                             GODOT ENGINE                               */
/*                        https://godotengine.org                         */
/**************************************************************************/
/* Copyright (c) 2014-present Godot Engine contributors (see AUTHORS.md). */
/* Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.                  */
/*                                                                        */
/* Permission is hereby granted, free of charge, to any person obtaining  */
/* a copy of this software and associated documentation files (the        */
/* "Software"), to deal in the Software without restriction, including    */
/* without limitation the rights to use, copy, modify, merge, publish,    */
/* distribute, sublicense, and/or sell copies of the Software, and to     */
/* permit persons to whom the Software is furnished to do so, subject to  */
/* the following conditions:                                              */
/*                                                                        */
/* The above copyright notice and this permission notice shall be         */
/* included in all copies or substantial portions of the Software.        */
/*                                                                        */
/* THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,        */
/* EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF     */
/* MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. */
/* IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY   */
/* CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,   */
/* TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE      */
/* SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.                 */
/**************************************************************************/

#include "streamline.h"

#include "core/config/engine.h"
#include "core/config/project_settings.h"
#include "core/object/object.h"
#ifdef STREAMLINE_ENABLED
#include "drivers/streamline/streamline_context.h"
#endif

Streamline *Streamline::singleton = nullptr;

void Streamline::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_parameter", "parameter_type", "value"), &Streamline::set_parameter);
	ClassDB::bind_method(D_METHOD("get_capability", "capability_type"), &Streamline::get_capability);

	BIND_ENUM_CONSTANT(STREAMLINE_PARAM_REFLEX_MODE);
	BIND_ENUM_CONSTANT(STREAMLINE_PARAM_REFLEX_FRAME_LIMIT_US);
	BIND_ENUM_CONSTANT(STREAMLINE_PARAM_DLSS_PRESET);
	BIND_ENUM_CONSTANT(STREAMLINE_PARAM_DLSS_RR_PRESET);

	BIND_ENUM_CONSTANT(STREAMLINE_CAPABILITY_DLSS);
	BIND_ENUM_CONSTANT(STREAMLINE_CAPABILITY_DLSS_G);
	BIND_ENUM_CONSTANT(STREAMLINE_CAPABILITY_DLSS_RR);
	BIND_ENUM_CONSTANT(STREAMLINE_CAPABILITY_NIS);
	BIND_ENUM_CONSTANT(STREAMLINE_CAPABILITY_REFLEX);
	BIND_ENUM_CONSTANT(STREAMLINE_CAPABILITY_PCL);
}

void Streamline::register_singleton() {
	GDREGISTER_CLASS(Streamline);
	Engine::get_singleton()->add_singleton(Engine::Singleton("Streamline", Streamline::get_singleton()));

	GLOBAL_DEF("rendering/streamline/streamline_log", false);
	GLOBAL_DEF(PropertyInfo(Variant::STRING, "rendering/streamline/dlss_preset", PROPERTY_HINT_ENUM, "?,F,G,H,I,J,K,L,M,N,O"), "?");
}

Streamline *Streamline::get_singleton() {
	return singleton;
}

Streamline::Streamline() {
	singleton = this;
}

Streamline::~Streamline() {
	singleton = nullptr;
}

void Streamline::update_project_settings() {
#ifdef STREAMLINE_ENABLED
	set_parameter(STREAMLINE_PARAM_DLSS_PRESET, GLOBAL_GET("rendering/streamline/dlss_preset"));
#endif
}

void Streamline::emit_marker(StreamlineMarkerType p_marker) {
#ifdef STREAMLINE_ENABLED
	StreamlineContext &sl_context = StreamlineContext::get();

	switch (p_marker) {
		case StreamlineMarkerType::STREAMLINE_MARKER_INITIALIZE_VULKAN:
		case StreamlineMarkerType::STREAMLINE_MARKER_INITIALIZE_D3D12:
			sl_context.initialize(p_marker == StreamlineMarkerType::STREAMLINE_MARKER_INITIALIZE_D3D12);
			return;
		case StreamlineMarkerType::STREAMLINE_MARKER_AFTER_DEVICE_CREATION:
			if (!sl_context.initialized || sl_context.slDLSSSetOptions != nullptr) {
				return; // Not initialized, or already done for the main device.
			}
			sl_context.load_functions_post_init();
			print_verbose(vformat("Streamline: NVIDIA DLSS is %s on this device.", sl_context.streamline_capabilities.dlss_available ? "available" : "not available"));

			// Load initial project settings.
			update_project_settings();
			return;
		case StreamlineMarkerType::STREAMLINE_MARKER_BEFORE_DEVICE_DESTROY:
			if (sl_context.initialized && sl_context.slShutdown) {
				sl_context.slShutdown();
				sl_context.slShutdown = nullptr;
			}
			sl_context.initialized = false;
			sl_context.registered_device = nullptr;
			sl_context.streamline_capabilities = StreamlineCapabilities();
			sl_context.slDLSSGetOptimalSettings = nullptr;
			sl_context.slDLSSGetState = nullptr;
			sl_context.slDLSSSetOptions = nullptr;
			sl_context.last_token = nullptr;
			return;
		case StreamlineMarkerType::STREAMLINE_MARKER_BEFORE_MESSAGE_LOOP:
			// A new frame token per engine iteration, needed for DLSS.
			// (Reflex sleep and PCL latency markers of NVIDIA's fork are part of the later Frame Generation/Reflex patch.)
			if (sl_context.initialized) {
				sl_context.get_new_frame_token();
			}
			return;
		default:
			return;
	}
#endif
}

void Streamline::set_parameter(StreamlineParameterType p_parameter_type, const Variant &p_value) {
	_THREAD_SAFE_METHOD_
	switch (p_parameter_type) {
#ifdef STREAMLINE_ENABLED
		case StreamlineParameterType::STREAMLINE_PARAM_DLSS_PRESET: {
			if (p_value.is_string()) {
				String preset = p_value;
				if (preset.length() == 1) {
					StreamlineContext::get().dlss_default_preset = (char)preset.get(0);
				}
			}
			break;
		}
#endif
		default:
			// Reflex and Ray Reconstruction parameters are accepted for API compatibility with NVIDIA's fork, but
			// those features are not part of this build.
			break;
	}
}

bool Streamline::get_capability(StreamlineCapabilityType p_capability_type) {
#ifdef STREAMLINE_ENABLED
	_THREAD_SAFE_METHOD_
	switch (p_capability_type) {
		case STREAMLINE_CAPABILITY_DLSS:
			return StreamlineContext::get().streamline_capabilities.dlss_available;
		case STREAMLINE_CAPABILITY_DLSS_G:
			return StreamlineContext::get().streamline_capabilities.dlss_g_available;
		case STREAMLINE_CAPABILITY_DLSS_RR:
			return StreamlineContext::get().streamline_capabilities.dlss_rr_available;
		case STREAMLINE_CAPABILITY_NIS:
			return StreamlineContext::get().streamline_capabilities.nis_available;
		case STREAMLINE_CAPABILITY_REFLEX:
			return StreamlineContext::get().streamline_capabilities.reflex_available;
		case STREAMLINE_CAPABILITY_PCL:
			return StreamlineContext::get().streamline_capabilities.pcl_available;
	}
#endif
	return false;
}

void Streamline::set_internal_parameter(const char *p_key, void *p_value) {
#ifdef STREAMLINE_ENABLED
	_THREAD_SAFE_METHOD_
	StreamlineContext &sl_context = StreamlineContext::get();
	if (!sl_context.initialized) {
		return;
	}
#if STREAMLINE_ENABLED_VULKAN
	if (strcmp(p_key, "vulkan_physical_device") == 0 && sl_context.is_initialized_for(false) && sl_context.registered_device == nullptr) {
		sl_context.streamline_capabilities = sl_context.enumerate_support_vulkan(p_value);
	}
	if (strcmp(p_key, "vulkan_device") == 0 && sl_context.is_initialized_for(false) && sl_context.registered_device == nullptr) {
		sl_context.registered_device = p_value;
	}
#endif
#if STREAMLINE_ENABLED_D3D12
	if (strcmp(p_key, "d3d12_adapter_luid") == 0 && sl_context.is_initialized_for(true) && sl_context.registered_device == nullptr) {
		sl_context.streamline_capabilities = sl_context.enumerate_support_d3d12(p_value);
	}
	if (strcmp(p_key, "d3d12_device") == 0 && sl_context.is_initialized_for(true) && sl_context.registered_device == nullptr) {
		sl_context.registered_device = p_value;
		sl_context.init_device_d3d12(p_value);
	}
#endif
	if (strcmp(p_key, "device_destroyed") == 0 && p_value != nullptr && p_value == sl_context.registered_device) {
		emit_marker(STREAMLINE_MARKER_BEFORE_DEVICE_DESTROY);
	}
#endif
}

void *Streamline::get_internal_parameter(StreamlineInternalParameterType p_internal_parameter_type) {
#ifdef STREAMLINE_ENABLED
	StreamlineContext &sl_context = StreamlineContext::get();
#if STREAMLINE_ENABLED_D3D12
	// Proxies are only handed out until the main device is registered (see registered_device).
	if (sl_context.is_initialized_for(true) && sl_context.registered_device == nullptr) {
		switch (p_internal_parameter_type) {
			case STREAMLINE_INTERNAL_PARAMETER_FUNC_D3D12GetInterface:
				return sl_context.func_D3D12GetInterface;
			case STREAMLINE_INTERNAL_PARAMETER_FUNC_D3D12CreateDevice:
				return sl_context.func_D3D12CreateDevice;
			case STREAMLINE_INTERNAL_PARAMETER_FUNC_DXGIGetDebugInterface1:
				return sl_context.func_DXGIGetDebugInterface1;
			case STREAMLINE_INTERNAL_PARAMETER_FUNC_CreateDXGIFactory:
				return sl_context.func_CreateDXGIFactory;
			case STREAMLINE_INTERNAL_PARAMETER_FUNC_CreateDXGIFactory1:
				return sl_context.func_CreateDXGIFactory1;
			case STREAMLINE_INTERNAL_PARAMETER_FUNC_CreateDXGIFactory2:
				return sl_context.func_CreateDXGIFactory2;
			default:
				break;
		}
	}
#endif
#if STREAMLINE_ENABLED_VULKAN
	if (p_internal_parameter_type == STREAMLINE_INTERNAL_PARAMETER_FUNC_vkGetInstanceProcAddr && sl_context.is_initialized_for(false)) {
		return sl_context.func_vkGetInstanceProcAddr;
	}
#endif
#endif
	return nullptr;
}
