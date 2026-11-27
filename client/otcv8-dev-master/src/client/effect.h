/*
 * Copyright (c) 2010-2017 OTClient <https://github.com/edubart/otclient>
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
 * THE SOFTWARE.
 */

#ifndef EFFECT_H
#define EFFECT_H

#include <framework/global.h>
#include <framework/core/timer.h>
#include "thing.h"

// @bindclass
class Effect : public Thing
{
    enum {
        EFFECT_TICKS_PER_FRAME = 75
    };

public:
    void draw(const Point& dest, bool animate = true, LightView* lightView = nullptr) override {}
    void draw(const Point& dest, int offsetX = 0, int offsetY = 0, bool animate = true, LightView* lightView = nullptr);
    
    void setId(uint32 id) override;
    uint32 getId() override { return m_id; }

    // UROBOROUS: efekt przypiety do kafla (sztandary, strefy czarow) i efekty barwione - notes/24
    void setPixelOffset(int x, int y) { m_pixelOffset = Point(x, y); }
    Point getPixelOffset() { return m_pixelOffset; }
    void setColor(const Color& color) { m_color = color; }
    void setOwnerId(uint32 ownerId) { m_ownerId = ownerId; }
    uint32 getOwnerId() { return m_ownerId; }
    void setDeep(bool deep) { m_deep = deep; }
    bool isDeep() { return m_deep; }
    void setLoop(bool loop) { m_loop = loop; }             // animacja w kolko zamiast jednego przebiegu
    void setPersistent(bool persistent) { m_persistent = persistent; } // nie znika sam po animacji
    void startAnimation() { m_animationTimer.restart(); }

    EffectPtr asEffect() { return static_self_cast<Effect>(); }
    bool isEffect() override { return true; }

    const ThingTypePtr& getThingType() override;
    ThingType *rawGetThingType() override;

protected:
    void onAppear() override;

private:
    uint16 m_id;
    Timer m_animationTimer;
    int m_animationPhase = 0;
    Point m_pixelOffset;
    Color m_color = Color::white;
    uint32 m_ownerId = 0;
    bool m_deep = false;
    bool m_loop = false;
    bool m_persistent = false;
};

#endif
