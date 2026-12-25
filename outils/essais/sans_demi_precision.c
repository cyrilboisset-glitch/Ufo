// Couche Vulkan de test : cache les calculs en demi-précision au moteur.
// Sans elle, llvmpipe (rendu logiciel, Mesa 25) perd la lumière du soleil dans le rendu Mobile de Godot dès
// qu'il projette des ombres : les captures mobiles faites sans carte graphique sont fausses.
// Usage : gcc -shared -fPIC -o /tmp/couche/libc16.so outils/essais/sans_demi_precision.c   (paquet libvulkan-dev)
//   puis VK_LAYER_PATH=/tmp/couche VK_INSTANCE_LAYERS=VK_LAYER_VIGIE_sans16, avec un fichier /tmp/couche/c16.json :
//   {"file_format_version":"1.1.0","layer":{"name":"VK_LAYER_VIGIE_sans16","type":"GLOBAL","library_path":"./libc16.so",
//    "api_version":"1.4.300","implementation_version":"1","description":"essai",
//    "functions":{"vkGetInstanceProcAddr":"ipa","vkGetDeviceProcAddr":"dpax"}}}
#include <vulkan/vulkan.h>
#include <vulkan/vk_layer.h>
#include <string.h>
#include <stdio.h>
static PFN_vkGetInstanceProcAddr gipa; static PFN_vkGetDeviceProcAddr gdpa; static VkInstance inst;
static PFN_vkGetPhysicalDeviceFeatures2 f2;
static void nettoie(VkPhysicalDeviceFeatures2 *f) {
  for (VkBaseOutStructure *p = (void *)f; p; p = p->pNext) {
    if (p->sType == VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_SHADER_FLOAT16_INT8_FEATURES) ((VkPhysicalDeviceShaderFloat16Int8Features *)p)->shaderFloat16 = 0;
    if (p->sType == VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES) ((VkPhysicalDeviceVulkan12Features *)p)->shaderFloat16 = 0;
  }
  fprintf(stderr, "COUCHE sans demi-precision\n");
}
static VKAPI_ATTR void VKAPI_CALL feat2(VkPhysicalDevice d, VkPhysicalDeviceFeatures2 *f) { f2(d, f); nettoie(f); }
static VKAPI_ATTR VkResult VKAPI_CALL creer(const VkInstanceCreateInfo *ci, const VkAllocationCallbacks *a, VkInstance *i) {
  VkLayerInstanceCreateInfo *l = (void *)ci->pNext;
  while (l && !(l->sType == VK_STRUCTURE_TYPE_LOADER_INSTANCE_CREATE_INFO && l->function == VK_LAYER_LINK_INFO)) l = (void *)l->pNext;
  gipa = l->u.pLayerInfo->pfnNextGetInstanceProcAddr; l->u.pLayerInfo = l->u.pLayerInfo->pNext;
  VkResult r = ((PFN_vkCreateInstance)gipa(0, "vkCreateInstance"))(ci, a, i);
  if (r == VK_SUCCESS) { inst = *i; f2 = (void *)gipa(*i, "vkGetPhysicalDeviceFeatures2"); if (!f2) f2 = (void *)gipa(*i, "vkGetPhysicalDeviceFeatures2KHR"); }
  return r;
}
static VKAPI_ATTR VkResult VKAPI_CALL creerd(VkPhysicalDevice d, const VkDeviceCreateInfo *ci, const VkAllocationCallbacks *a, VkDevice *o) {
  VkLayerDeviceCreateInfo *l = (void *)ci->pNext;
  while (l && !(l->sType == VK_STRUCTURE_TYPE_LOADER_DEVICE_CREATE_INFO && l->function == VK_LAYER_LINK_INFO)) l = (void *)l->pNext;
  PFN_vkGetInstanceProcAddr g = l->u.pLayerInfo->pfnNextGetInstanceProcAddr; gdpa = l->u.pLayerInfo->pfnNextGetDeviceProcAddr; l->u.pLayerInfo = l->u.pLayerInfo->pNext;
  return ((PFN_vkCreateDevice)g(inst, "vkCreateDevice"))(d, ci, a, o);
}
static VKAPI_ATTR PFN_vkVoidFunction VKAPI_CALL dpa(VkDevice d, const char *n) { if (!strcmp(n, "vkGetDeviceProcAddr")) return (void *)dpa; return gdpa(d, n); }
__attribute__((visibility("default"))) VKAPI_ATTR PFN_vkVoidFunction VKAPI_CALL ipa(VkInstance i, const char *n) {
  if (!strcmp(n, "vkGetInstanceProcAddr")) return (void *)ipa;
  if (!strcmp(n, "vkCreateInstance")) return (void *)creer;
  if (!strcmp(n, "vkCreateDevice")) return (void *)creerd;
  if (!strcmp(n, "vkGetDeviceProcAddr")) return (void *)dpa;
  if (!strcmp(n, "vkGetPhysicalDeviceFeatures2") || !strcmp(n, "vkGetPhysicalDeviceFeatures2KHR")) return (void *)feat2;
  return gipa ? gipa(i, n) : 0;
}
__attribute__((visibility("default"))) VKAPI_ATTR PFN_vkVoidFunction VKAPI_CALL dpax(VkDevice d, const char *n) { return dpa(d, n); }
