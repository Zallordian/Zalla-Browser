/** Accent colors carried over from the iPhone app. Hex values match ZallaTheme.swift. */

export interface Theme {
  id: string
  name: string
  group: 'signature' | 'color' | 'theme' | 'season'
  primary: string
  bright: string
  deep: string
  highlight: string
  gradientEnd: string
}

export const themes: Theme[] = [
  { id: 'zallaRed', name: 'Zalla Red', group: 'signature', primary: '#E33B4F', bright: '#FF5266', deep: '#A91F36', highlight: '#FF6B63', gradientEnd: '#D83B72' },
  { id: 'ocean', name: 'Ocean', group: 'signature', primary: '#1F8A9E', bright: '#2EB7C9', deep: '#0F5C6B', highlight: '#5DD0DC', gradientEnd: '#2A6FBF' },
  { id: 'forest', name: 'Forest', group: 'signature', primary: '#2F7A4A', bright: '#4A9B64', deep: '#1B4D30', highlight: '#6BB87A', gradientEnd: '#3A6B3F' },
  { id: 'space', name: 'Space', group: 'signature', primary: '#6B7CFF', bright: '#8B9BFF', deep: '#3A4499', highlight: '#B0A0FF', gradientEnd: '#9B6BFF' },
  { id: 'orange', name: 'Orange', group: 'color', primary: '#F06A2F', bright: '#FF8A4A', deep: '#B54716', highlight: '#FF9B6B', gradientEnd: '#F08A3C' },
  { id: 'yellow', name: 'Yellow', group: 'color', primary: '#E0A21A', bright: '#F5C84B', deep: '#A87410', highlight: '#FFD56A', gradientEnd: '#E8B84A' },
  { id: 'green', name: 'Green', group: 'color', primary: '#2FA866', bright: '#4BC98A', deep: '#1E7A4A', highlight: '#6ED9A0', gradientEnd: '#3BBF8A' },
  { id: 'blue', name: 'Blue', group: 'color', primary: '#2F6FED', bright: '#5B8FFF', deep: '#1E4BB8', highlight: '#7AA7FF', gradientEnd: '#4B7CF0' },
  { id: 'indigo', name: 'Indigo', group: 'color', primary: '#4F5BD5', bright: '#6E78E8', deep: '#343CA8', highlight: '#8B93F0', gradientEnd: '#5A4FD0' },
  { id: 'violet', name: 'Violet', group: 'color', primary: '#8B3DDB', bright: '#A85CF0', deep: '#5E2499', highlight: '#C07AFF', gradientEnd: '#9B4DE0' },
  { id: 'jungle', name: 'Jungle', group: 'theme', primary: '#8DB63C', bright: '#A8D354', deep: '#4E6F1E', highlight: '#C5E27A', gradientEnd: '#3F9B4E' },
  { id: 'volcano', name: 'Volcano', group: 'theme', primary: '#E8481C', bright: '#FF6A2E', deep: '#9E2410', highlight: '#FFA14A', gradientEnd: '#FF8A1E' },
  { id: 'deepOcean', name: 'Deep Ocean', group: 'theme', primary: '#14A3B8', bright: '#3CD0E0', deep: '#0B5F70', highlight: '#8FEAF0', gradientEnd: '#1E7FC4' },
  { id: 'arcade', name: 'Retro Arcade', group: 'theme', primary: '#FF4FB0', bright: '#FF7AC8', deep: '#A3216F', highlight: '#FFE35A', gradientEnd: '#4F7BFF' },
  { id: 'neonCity', name: 'Neon City', group: 'theme', primary: '#E83CFF', bright: '#FF6BFF', deep: '#8A1FA8', highlight: '#5CF2FF', gradientEnd: '#2AD9FF' },
  { id: 'arctic', name: 'Arctic', group: 'theme', primary: '#5AB8E8', bright: '#8AD2F5', deep: '#2A7BAF', highlight: '#CBEFFF', gradientEnd: '#7FA8F5' },
  { id: 'cherryBlossom', name: 'Cherry Blossom', group: 'theme', primary: '#F0709C', bright: '#FF92B8', deep: '#B03F68', highlight: '#FFC2D6', gradientEnd: '#E86FB8' },
  { id: 'northwoods', name: 'Northwoods', group: 'theme', primary: '#2E6B4F', bright: '#4A8F6C', deep: '#173D2C', highlight: '#F2B84B', gradientEnd: '#D49A3A' },
  { id: 'lakeSuperior', name: 'Lake Superior', group: 'theme', primary: '#4A6F8F', bright: '#6B8FAF', deep: '#2B4560', highlight: '#FF7A2F', gradientEnd: '#7F95A8' },
  { id: 'midnightEmber', name: 'Midnight Ember', group: 'theme', primary: '#C2361F', bright: '#E85A33', deep: '#6E160C', highlight: '#FFB067', gradientEnd: '#F07A24' },
  { id: 'aurora', name: 'Aurora', group: 'theme', primary: '#3FD9A0', bright: '#6FF0BE', deep: '#1E7F66', highlight: '#B48CFF', gradientEnd: '#8A5CF0' },
  { id: 'oledVoid', name: 'OLED Void', group: 'theme', primary: '#9AA4B5', bright: '#C3CAD6', deep: '#5E6675', highlight: '#E6EAF0', gradientEnd: '#9AA4B5' },
  { id: 'newYear', name: "New Year's", group: 'season', primary: '#D4AF37', bright: '#F0CF60', deep: '#8F7420', highlight: '#FFF1B0', gradientEnd: '#C0C6D0' },
  { id: 'winter', name: 'Winter', group: 'season', primary: '#6FA8DC', bright: '#9CC8EE', deep: '#3C6E9E', highlight: '#E6F3FF', gradientEnd: '#8FA0E8' },
  { id: 'valentines', name: "Valentine's Day", group: 'season', primary: '#E0457B', bright: '#FF6F9C', deep: '#A0234F', highlight: '#FFC1D3', gradientEnd: '#C2185B' },
  { id: 'stPatricks', name: "Saint Patrick's Day", group: 'season', primary: '#1FA64A', bright: '#3FCB6B', deep: '#0F6B2E', highlight: '#F2D16B', gradientEnd: '#2E8B57' },
  { id: 'easter', name: 'Easter', group: 'season', primary: '#B79CF0', bright: '#CDB8FF', deep: '#7A60B8', highlight: '#FFF0A8', gradientEnd: '#8FD6C8' },
  { id: 'spring', name: 'Spring', group: 'season', primary: '#6CC070', bright: '#8FDB8F', deep: '#3E8A45', highlight: '#FFD1E0', gradientEnd: '#E88AB0' },
  { id: 'memorialDay', name: 'Memorial Day', group: 'season', primary: '#3A5BA8', bright: '#5A7BC8', deep: '#1C2F5C', highlight: '#D23C3C', gradientEnd: '#B33A3A' },
  { id: 'summer', name: 'Summer', group: 'season', primary: '#FFB020', bright: '#FFC94D', deep: '#C77A00', highlight: '#FFE38A', gradientEnd: '#FF6A4D' },
  { id: 'fourthOfJuly', name: 'Fourth of July', group: 'season', primary: '#D7263D', bright: '#F04A5E', deep: '#8F1626', highlight: '#FFFFFF', gradientEnd: '#2F5DCC' },
  { id: 'halloween', name: 'Halloween', group: 'season', primary: '#F07A1A', bright: '#FF9A3D', deep: '#A8480A', highlight: '#B26BFF', gradientEnd: '#8E3FD6' },
  { id: 'harvest', name: 'Fall Harvest', group: 'season', primary: '#C8642A', bright: '#E0853F', deep: '#8A3D17', highlight: '#F2C14E', gradientEnd: '#A6451F' },
  { id: 'christmas', name: 'Christmas', group: 'season', primary: '#C8102E', bright: '#E8394F', deep: '#7F0A1C', highlight: '#F4D58D', gradientEnd: '#1E7B45' }
]

export const defaultThemeId = 'zallaRed'

export const themeGroups: { id: Theme['group']; label: string }[] = [
  { id: 'signature', label: 'Signature' },
  { id: 'color', label: 'Colors' },
  { id: 'theme', label: 'Themes' },
  { id: 'season', label: 'Seasons' }
]

export function themeById(id: string): Theme {
  return themes.find((theme) => theme.id === id) ?? themes[0]
}
